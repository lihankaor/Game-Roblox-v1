-- MoHinh3D: dựng mô hình 3D lấy từ file .obj (tool đã đọc thành lưới gọn) cho diễn viên khi Play.
-- Dữ liệu nằm trong workspace.DienVien.<tên>.MoHinh3D (các StringValue Phan001..), plugin nạp từ tool.
-- Lưới dựng bằng EditableMesh, gắn vào HumanoidRootPart, thân Roblox bị ẩn đi.
-- Mô hình .obj là tượng tĩnh (không có xương) nên đi, chạy, bay theo diễn viên nhưng tay chân không cử động.
local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")

local M = {}

local function docDuLieu(f: Instance): any
	local ds = {}
	for i = 1, (f:GetAttribute("SoPhan") :: number?) or 0 do
		local sv = f:FindFirstChild(string.format("Phan%03d", i)) :: StringValue?
		if not sv then
			return nil
		end
		ds[i] = sv.Value
	end
	return HttpService:JSONDecode(table.concat(ds))
end

-- chiều cao thân (chân -> đỉnh đầu) và khoảng từ tâm HumanoidRootPart xuống chân
local function soDoThan(m: Model): (number, number)
	local hum = m:FindFirstChildOfClass("Humanoid")
	local hrp = m:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dau = m:FindFirstChild("Head") :: BasePart?
	if not (hum and hrp) then
		return 5, 3
	end
	local chan = hrp.Size.Y / 2 + hum.HipHeight
	local dinh = if dau then (dau.Position.Y + dau.Size.Y / 2 - hrp.Position.Y) else 2.5
	return math.max(1, chan + dinh), chan
end

local EncodingService = game:GetService("EncodingService")

-- ảnh texture (RGB thô, base64) -> EditableImage; nil nếu không có hoặc Studio chưa cho phép
local function dungAnh(d: any): any?
	local a = d.anh
	if not (a and a.rgb and d.uv and d.fu) then
		return nil
	end
	local ok, kq = pcall(function()
		local rgb = EncodingService:Base64Decode(buffer.fromstring(a.rgb))
		local n = a.rong * a.cao
		local ra = buffer.create(n * 4)
		for i = 0, n - 1 do
			local j = i * 3
			buffer.writeu32(ra, i * 4, buffer.readu8(rgb, j) + buffer.readu8(rgb, j + 1) * 256
				+ buffer.readu8(rgb, j + 2) * 65536 + 0xFF000000)
		end
		local ei = AssetService:CreateEditableImage({ Size = Vector2.new(a.rong, a.cao) })
		ei:WritePixelsBuffer(Vector2.zero, Vector2.new(a.rong, a.cao), ra)
		return ei
	end)
	if not ok then
		warn("[PHIM] Không dán được ảnh texture (cần Home > Game Settings > Security > Allow Mesh / Image APIs), dùng màu thay thế: " .. tostring(kq))
		return nil
	end
	return kq
end

local function dungLuoi(d: any, k: number): MeshPart
	local v, f, c = d.v, d.f, d.c
	local anh = dungAnh(d)
	local viTri = table.create(#v // 3)
	for i = 1, #v, 3 do
		viTri[(i + 2) // 3] = Vector3.new(v[i] * k, v[i + 1] * k, v[i + 2] * k)
	end
	local em = AssetService:CreateEditableMesh({})
	local vid = em:BatchAdd(Enum.MeshAttribute.Vertex, viTri)
	local mat = table.create(#f // 3)
	for i = 1, #f, 3 do
		mat[(i + 2) // 3] = { vid[f[i] + 1], vid[f[i + 1] + 1], vid[f[i + 2] + 1] }
	end
	local fid = em:BatchAdd(Enum.MeshAttribute.Face, mat)
	if anh then
		local u = d.uv
		local ds = table.create(#u // 2)
		for i = 1, #u, 2 do
			ds[(i + 1) // 2] = Vector2.new(u[i] / 65535, u[i + 1] / 65535)
		end
		local uid = em:BatchAdd(Enum.MeshAttribute.UV, ds)
		local fu = d.fu
		local goc = table.create(#fid)
		for t = 1, #fid do
			local b = (t - 1) * 3
			goc[t] = { uid[fu[b + 1] + 1], uid[fu[b + 2] + 1], uid[fu[b + 3] + 1] }
		end
		em:BatchSetFaceAttributes(fid, goc)
	elseif d.p and #d.p > 0 and c and #c == #f then
		local mau, alpha = table.create(#d.p), table.create(#d.p, 1)
		for i, p in d.p do
			mau[i] = Color3.fromRGB(p[1], p[2], p[3])
		end
		local cid = em:BatchAdd(Enum.MeshAttribute.Color, mau, alpha)
		local goc = table.create(#fid)
		for t = 1, #fid do
			local b = (t - 1) * 3
			goc[t] = { cid[c[b + 1] + 1], cid[c[b + 2] + 1], cid[c[b + 3] + 1] }
		end
		em:BatchSetFaceAttributes(fid, goc)
	end
	local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
	})
	mp.Name = "MoHinh3D_Luoi"
	mp.Color = Color3.new(1, 1, 1)
	if anh then
		mp.TextureContent = Content.fromObject(anh)
	end
	mp.Material = Enum.Material.SmoothPlastic
	mp.Anchored = false
	mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
	mp.Massless = true
	mp.CastShadow = true
	return mp
end

-- CÁCH CHÍNH: tool đã ghi lưới thành file .mesh + ảnh màu vào thư mục Studio (rbxasset://) -> MeshPart đọc thẳng file,
-- KHÔNG cần bật Game Settings > Security > Allow Mesh / Image APIs (EditableMesh bị Roblox chặn khi Play nếu chưa bật).
-- Trả về (part, chiều cao studs) hoặc nil nếu không có file.
local function dungTep(d: any, tiLe: number): (BasePart?, number)
	if type(d.tep_mesh) ~= "string" or d.tep_mesh == "" then
		return nil, 0
	end
	-- đọc file .mesh thành MeshPart (lỗi nếu file không có: Studio vừa cập nhật sang thư mục mới chưa Nạp lại)
	local ok, mp = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(d.tep_mesh), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
	end)
	if not ok or not mp then
		warn("[PHIM] Không đọc được file mô hình 3D " .. tostring(d.tep_mesh) .. ": " .. tostring(mp))
		return nil, 0
	end
	mp.Name = "MoHinh3D_Luoi"
	mp.Size = mp.MeshSize * tiLe
	mp.Color = Color3.new(1, 1, 1)
	if type(d.tep_anh) == "string" and d.tep_anh ~= "" then
		mp.TextureID = d.tep_anh
	end
	mp.Material = Enum.Material.SmoothPlastic
	mp.Anchored = false
	mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
	mp.Massless = true
	mp.CastShadow = true
	return mp, mp.Size.Y
end

local THAN = {}
for _, t in { "Head", "UpperTorso", "LowerTorso", "Torso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm",
	"RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
	"Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
	THAN[t] = true
end

-- ẩn thân Roblox (giữ bong bóng thoại, đồ cầm tay vẫn hiện)
local function anThan(m: Model, luoi: BasePart)
	local function an(x: Instance)
		if x == luoi or x:IsDescendantOf(luoi) then
			return
		end
		if x:IsA("BasePart") then
			if (x.Parent == m and THAN[x.Name]) or (x.Parent and x.Parent:IsA("Accessory")) then
				x.Transparency = 1
			end
		elseif x:IsA("Decal") and x.Parent and x.Parent.Name == "Head" then
			x.Transparency = 1
		elseif x:IsA("SurfaceGui") and x.Name == "Mat" then
			-- mặt hoạt hình vẽ trên đầu: giữ tắt kể cả khi hành động bật lại
			x.Enabled = false
			x:GetPropertyChangedSignal("Enabled"):Connect(function()
				if x.Enabled then
					x.Enabled = false
				end
			end)
		end
	end
	for _, x in m:GetDescendants() do
		an(x)
	end
	m.DescendantAdded:Connect(function(x)
		task.defer(an, x)
	end)
end

local function apMot(m: Model)
	if m:GetAttribute("MoHinh3D_DaDung") then
		return
	end
	local f = m:FindFirstChild("MoHinh3D")
	local hrp = m:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (f and hrp) then
		return
	end
	local d = docDuLieu(f)
	if not d then
		warn("[PHIM] Thiếu dữ liệu mô hình 3D của " .. m.Name)
		return
	end
	local cao, chan = soDoThan(m)
	local caoMoi = cao * (d.he_so or 1)
	local k = caoMoi / (d.cao_chuan or 5) / 1000
	local luoi: BasePart
	local caoLuoi = 0
	local tepP, tepCao = dungTep(d, caoMoi / (d.cao_chuan or 5))
	if tepP then
		luoi, caoLuoi = tepP, tepCao
	else
		local mp = dungLuoi(d, k)
		luoi, caoLuoi = mp, mp.Size.Y
	end
	local w = Instance.new("Weld")
	w.Part0 = hrp
	w.Part1 = luoi
	-- lưới đã canh giữa: đáy lưới đặt đúng chân diễn viên
	w.C0 = CFrame.new(0, -chan + caoLuoi / 2, 0)
	w.Parent = luoi
	luoi.CFrame = hrp.CFrame * w.C0
	luoi.Parent = m
	anThan(m, luoi)
	m:SetAttribute("MoHinh3D_DaDung", true)
end

-- dựng cho mọi diễn viên có mô hình 3D; trả về số diễn viên đã dựng
function M.apDung(thuMuc: Instance?): number
	local so = 0
	if not thuMuc then
		return 0
	end
	local hong = {}
	local loiDau = nil
	for _, m in thuMuc:GetChildren() do
		if m:IsA("Model") and m:FindFirstChild("MoHinh3D") then
			local ok, loi = pcall(apMot, m)
			if ok then
				so += 1
			else
				warn("[PHIM] Không dựng được mô hình 3D của " .. m.Name .. ": " .. tostring(loi))
				table.insert(hong, m.Name)
				loiDau = loiDau or tostring(loi)
			end
		end
	end
	-- báo tool (qua plugin phía máy chủ): mô hình không hiện -> tool hướng dẫn bật Allow Mesh / Image APIs
	task.spawn(function()
		local goc = game:GetService("ReplicatedStorage"):FindFirstChild("PhimHuyen")
		local sk = goc and goc:WaitForChild("BaoTool", 5)
		if sk and sk:IsA("RemoteEvent") then
			if #hong > 0 then
				sk:FireServer("mo_hinh_loi", table.concat(hong, ", "), loiDau)
			elseif so > 0 then
				sk:FireServer("mo_hinh_ok", "", "")
			end
		end
	end)
	return so
end

return M
