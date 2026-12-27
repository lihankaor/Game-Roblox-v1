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

-- NHÂN VẬT CÓ KHỚP (mô hình có khớp, d.vo): giữ khung xương, đầu, tóc và mặt động của Roblox; mỗi bộ phận thân được bọc
-- bằng 1 lưới riêng hàn vào đúng bộ phận đó nên tay chân cử động như thường. Khớp được dời về đúng chỗ của mô hình.
local KHOP_VO = {
	{ "LowerTorso", "HumanoidRootPart", "Root" }, { "UpperTorso", "LowerTorso", "Waist" }, { "Head", "UpperTorso", "Neck" },
	{ "LeftUpperArm", "UpperTorso", "LeftShoulder" }, { "LeftLowerArm", "LeftUpperArm", "LeftElbow" }, { "LeftHand", "LeftLowerArm", "LeftWrist" },
	{ "RightUpperArm", "UpperTorso", "RightShoulder" }, { "RightLowerArm", "RightUpperArm", "RightElbow" }, { "RightHand", "RightLowerArm", "RightWrist" },
	{ "LeftUpperLeg", "LowerTorso", "LeftHip" }, { "LeftLowerLeg", "LeftUpperLeg", "LeftKnee" }, { "LeftFoot", "LeftLowerLeg", "LeftAnkle" },
	{ "RightUpperLeg", "LowerTorso", "RightHip" }, { "RightLowerLeg", "RightUpperLeg", "RightKnee" }, { "RightFoot", "RightLowerLeg", "RightAnkle" },
}
-- GÓC TAY CHỐNG XUYÊN (2026-12-27, người dùng: cơ thể không được xuyên bộ phận nào vào nhau): dò sẵn trên lưới 3D của từng bộ áo.
-- Mỗi dòng: khoá dáng = vai trái x,y,z, khuỷu trái, cổ tay trái, vai phải, khuỷu phải, cổ tay phải (độ), rồi tuỳ dáng: dời vai trái, vai phải (stud). HanhDong.lua đọc qua PH_SuaTay.
-- Khoá ghi một lần ở KHOA_TAY, mỗi bộ áo chỉ ghi số thứ tự khoá (file phải dưới 200.000 ký tự).
local KHOA_TAY = [[
@ammung
@cheer
@chegieu#0.00
@chegieu#0.50
@chegieu#1.00
@chegieu#1.50
@chegieu#2.00
@chegieu#2.50
@chegieu#3.00
@chegieu#3.50
@chegieu#4.00
@chegieu#4.50
@chegieu#5.00
@chegieu#5.50
@chongnanh#0.00
@chongnanh#0.50
@chongnanh#1.00
@chongnanh#1.50
@chongnanh#2.00
@chongnanh#2.50
@chongnanh#3.00
@chongnanh#3.50
@chongnanh#4.00
@chongnanh#4.50
@chongnanh#5.00
@chongnanh#5.50
@climb
@dance
@fall
@gaidau#0.00
@gaidau#0.50
@gaidau#1.00
@gaidau#1.50
@gaidau#2.00
@gaidau#2.50
@gaidau#3.00
@gaidau#3.50
@gaidau#4.00
@gaidau#4.50
@gaidau#5.00
@gaidau#5.50
@giudam
@jump
@laugh
@nghi
@nhunvai
@omat#0.00
@omat#0.50
@omat#1.00
@omat#1.50
@omat#2.00
@omat#2.50
@omat#3.00
@omat#3.50
@omat#4.00
@omat#4.50
@omat#5.00
@omat#5.50
@point
@ronren
@run
@runso#0.00
@runso#0.50
@runso#1.00
@runso#1.50
@runso#2.00
@runso#2.50
@runso#3.00
@runso#3.50
@runso#4.00
@runso#4.50
@runso#5.00
@runso#5.50
@slash
@song
@tat2#0.00
@tat2#0.27
@tat2#0.53
@tat2#0.80
@tat2#1.07
@tat2#1.33
@tat2#1.60
@tat2#1.87
@tat2#2.13
@tat2#2.40
@tat2#2.67
@tat2#2.93
@walk
@wave
cc|vt0,0,-7|vp158,0,34|kt10,0,0|kp22,0,0
cc|vt0,0,-7|vp55,0,-15|kt10,0,0|kp35,0,0
cc|vt0,0,-7|vp80,0,-5|kt10,0,0|kp10,0,0
cc|vt0,0,-7|vp95,0,0|kt10,0,0|kp5,0,0
cc|vt10,0,12|vp10,0,-12|kt10,0,0|kp10,0,0
cc|vt140,0,-40|vp140,0,40|kt15,0,0|kp15,0,0
cc|vt150,0,-28|vp150,0,28|kt18,0,0|kp18,0,0
cc|vt20,0,-40|vp20,0,40|kt40,0,0|kp40,0,0
cc|vt42,0,-10|vp42,0,10|kt92,0,0|kp92,0,0
cc|vt45,0,-25|vp45,0,25|kt30,0,0|kp30,0,0
cc|vt55,0,15|vp0,0,7|kt35,0,0|kp10,0,0
cc|vt62,0,-12|vp62,0,12|kt28,0,0|kp28,0,0
cc|vt62,0,-34|vp62,0,34|kt72,0,0|kp72,0,0
dau-10,0,0|lung-25,0,0|vt62,0,10|vp62,0,-10|kt28,0,0|kp28,0,0|ht88,0,0|hp88,0,0|gt-15,0,0|gp-15,0,0
dau-10,0,0|lung-30,0,0|vt60,0,30|vp60,0,-30|kt70,0,0|kp70,0,0
dau-15,0,0|lung-45,0,0|vt10,0,0|vp10,0,0
dau-15,0,0|vt150,0,-40|vp150,0,40|kt110,0,0|kp110,0,0
dau-18,0,0|lung-6,0,0|vp125,0,-30|kp115,0,0
dau-20,0,0|lung-40,0,0|vt50,0,0|vp50,0,0
dau-20,0,0|lung-70,0,0|vt15,0,0|vp15,0,0
dau-20,0,0|vt115,0,28|vp115,0,-28|kt95,0,0|kp95,0,0
dau-20,0,0|vt60,0,20|vp60,0,-20|kt40,0,0|kp40,0,0|ht120,0,0|hp120,0,0|gt-120,0,0|gp-120,0,0
dau-22,0,0
dau-30,0,0|lung-12,0,0|vt0,0,3|vp0,0,-3
dau-30,0,0|lung-40,0,0|vt20,0,0|vp20,0,0
dau-35,0,0|vt5,0,0|vp5,0,0
dau-4,0,8|lung-4,0,0|vt45,0,-25|vp45,0,25|kt30,0,0|kp30,0,0
dau0,-15,8|lung0,12,0|vt0,0,-30|vp160,0,-25|kt60,0,0|kp110,0,0
dau0,-18,0|vt80,0,-10|vp80,0,-10|kt20,0,0|kp20,0,0
dau0,-30,0|vt90,0,0|vp0,0,10|kt90,0,0
dau0,-55,0
dau0,0,-8|lung-5,0,0|vt55,0,15|kt35,0,0
dau0,0,-8|vp165,0,-25|kp25,0,0
dau0,0,-8|vp165,0,10|kp25,0,0
dau0,0,0|vt0,0,-30|vp0,0,30|kt60,0,0|kp60,0,0
dau0,0,12|lung-5,0,8|vp110,0,-20|kp120,0,0
dau0,0,12|vt15,0,-35|vp15,0,35|kt75,0,0|kp75,0,0
dau0,0,15|vp80,0,0|kp70,0,0
dau0,0,18|vt70,0,30|vp70,0,-30|kt90,0,0|kp90,0,0
dau0,0,20|lung0,0,10|vp120,0,-20|kp120,0,0
dau0,18,0|vt80,0,10|vp80,0,10|kt20,0,0|kp20,0,0
dau0,30,0|vt0,0,-10|vp90,0,0|kp90,0,0
dau0,55,0
dau0,70,0|lung0,20,0|vt62,0,10|vp62,0,-10|kt28,0,0|kp28,0,0|ht88,0,0|hp88,0,0|gt-15,0,0|gp-15,0,0
dau10,0,0|lung-15,0,0|vt0,0,-40|vp0,0,40|kt60,0,0|kp60,0,0
dau10,0,0|lung12,0,0|vt0,0,-30|vp0,0,30|kt60,0,0|kp60,0,0
dau10,0,0|lung5,0,0|vt30,0,-70|vp30,0,70|kt20,0,0|kp20,0,0
dau10,0,0|lung6,0,0|vt0,0,-30|vp0,0,30|kt60,0,0|kp60,0,0
dau12,0,0|lung-14,0,0|vt84,0,-26|vp72,0,42
dau12,0,0|lung-18,0,0|vt70,0,-20|vp70,0,20|kt100,0,0|kp100,0,0
dau12,0,0|lung12,0,0|vt165,0,-30|vp165,0,30|kt20,0,0|kp20,0,0
dau15,0,0|lung15,0,0|vt175,0,-10|vp175,0,10
dau15,0,0|lung15,0,0|vt60,0,-50|vp60,0,50|kt30,0,0|kp30,0,0
dau15,0,0|vt0,0,-10|vp0,0,10
dau15,0,0|vt110,0,25|vp110,0,-25|kt110,0,0|kp110,0,0
dau16,0,0|lung10,0,0|vt25,0,-35|vp25,0,35|kt60,0,0|kp60,0,0
dau25,0,0|lung18,0,0|vt30,0,0|vp30,0,0
dau4,0,0|lung-8,0,0|vp80,0,-5|kp10,0,0
dau4,0,0|vp108,0,-6|kp18,0,0
dau4,0,0|vp128,0,10|kp18,0,0
dau40,0,0|lung10,0,0
dau5,0,0|vp95,0,55|kp120,0,0
dau5,0,10|vp70,0,-25|kp125,0,0
dau6,0,0|lung-14,0,-5.4|vt48,0,14|vp54,0,-15|kt30,0,0|kp34,0,0
dau6,0,0|lung-14,0,0|vt48,0,14|vp54,0,-6|kt30,0,0|kp34,0,0
dau6,0,0|lung-14,0,5.4|vt48,0,14|vp54,0,3|kt30,0,0|kp34,0,0
dau6,0,0|lung-6,0,0|vp55,0,-15|kp35,0,0
dau8,0,0|vp75,0,-30|kp120,0,0
dau8,0,0|vt150,0,-46|vp96,0,30|ht62,0,0|hp-24,0,0|gt-80,0,0|gp-30,0,0
hp60,0,0|gp-90,0,0
lung-10,0,0|vt60,0,-40|vp60,0,40|kt70,0,0|kp70,0,0|ht25,0,0|hp25,0,0|gt-35,0,0|gp-35,0,0
lung-10,0,0|vt70,0,25|vp70,0,-25|kt120,0,0|kp120,0,0|ht15,0,0|hp15,0,0|gt-25,0,0|gp-25,0,0
lung-12,0,0|vp90,0,0
lung-15,-25,0|vt40,0,-10|vp90,0,0|kt90,0,0|kp0,0,0
lung-15,0,0|vt90,0,10|vp90,0,-10
lung-25,0,0|vt110,0,-30|vp110,0,30|kt100,0,0|kp100,0,0|ht70,0,0|hp70,0,0|gt-110,0,0|gp-110,0,0
lung-30,0,0|vt120,0,0|vp120,0,0
lung0,-25,0|vt90,0,10|vp60,0,-20|kp110,0,0
lung0,0,-10|vt20,0,-10|vp30,0,-30|ht0,0,-10
lung0,0,-12|vt30,0,-60|vp140,0,50
lung0,0,10|vt20,0,-10|vp160,0,30
lung0,25,0|vt60,0,20|vp90,0,-10|kt110,0,0
lung0,30,0|vt60,0,-10|vp50,0,45|kt90,0,0|kp110,0,0
lung12,0,0|vt170,0,-20|vp170,0,20
lung15,0,0|vt40,0,0|vp40,0,0|ht95,0,0|hp95,0,0|gt-125,0,0|gp-125,0,0
lung16,0,0|vt44,0,34|vp38,0,-34|kt16,0,0|kp20,0,0|ht28,0,0|hp-12,0,0|gt-14,0,0|gp-8,0,0
vp0,0,120|hp50,0,0|gt-40,0,0
vp100,0,-15|kp15,0,0
vp105,0,-35|kp120,0,0
vp160,0,-20|kp100,0,0
vp160,0,0|kp20,0,0
vp165,0,10
vp175,0,0
vp175,0,5|kp0,0,0
vp175,0,5|kp5,0,0
vp30,0,100|kp40,0,0
vp55,0,-5|kp15,0,0
vp60,0,-10
vp70,0,-5|kp15,0,0
vp80,0,-15|kp15,0,0
vp80,0,0|kp0,0,0|tp60,0,0
vp80,0,0|kp70,0,0
vp80,0,0|kp70,0,0|tp-20,0,0
vp90,0,0
vt-20,0,0|vp-20,0,0|kt30,0,0|kp30,0,0
vt0,0,-120|ht50,0,0|gp-40,0,0
vt0,0,-120|vp0,0,120
vt0,0,-120|vp0,0,120|hp90,0,0
vt0,0,-120|vp62,0,-10|kt28,0,0|kp28,0,0|ht88,0,0|hp88,0,0|gt-15,0,0|gp-15,0,0
vt0,0,-130|vp0,0,130|ht0,0,-25|hp0,0,25
vt0,0,-145|vp0,0,145
vt0,0,-150|vp0,0,150
vt0,0,-150|vp62,0,-10|kt28,0,0|kp28,0,0|ht88,0,0|hp88,0,0|gt-15,0,0|gp-15,0,0
vt0,0,-25|vp0,0,25|kt60,0,0|kp60,0,0|hp50,0,0|gp-60,0,0
vt0,0,-25|vp0,0,25|kt60,0,0|kp60,0,0|ht50,0,0|gt-60,0,0
vt0,0,-30|vp0,0,30|kt60,0,0|kp60,0,0
vt0,0,-4|vp0,0,4
vt0,0,-96|vp0,0,12
vt0,0,0|vp0,0,0
vt10,0,0|vp10,0,0|gt-90,0,0|gp-90,0,0
vt112,0,22|vp112,0,-22|kt118,0,0|kp118,0,0
vt120,0,30|vp120,0,-30|kt110,0,0|kp110,0,0
vt15,0,-15|vp15,0,15|ht88,0,0|hp88,0,0
vt150,0,-60|vp150,0,60|kt100,0,0|kp100,0,0
vt150,0,-70|vp150,0,70|kt120,0,0|kp120,0,0|tt0,0,0
vt160,0,-20|vp160,0,20|kt30,0,0|kp30,0,0|ht0,0,-20|gt-60,0,0
vt170,0,0|vp170,0,0
vt172,0,-14|vp172,0,14|ht14,0,-12|hp14,0,12|gt-22,0,0|gp-22,0,0
vt20,0,-160|vp20,0,160
vt20,0,0|vp20,0,0|ht85,0,-35|hp85,0,35|gt-100,0,0|gp-100,0,0
vt52,0,8|vp52,0,-8|kt24,0,0|kp24,0,0|ht62,0,-34|hp62,0,34|gt-58,0,0|gp-58,0,0
vt60,0,10
vt60,0,30|vp60,0,-30|kt70,0,0|kp70,0,0
vt60,0,40|vp30,0,-30|kt90,0,0|kp50,0,0
vt60,0,40|vp40,0,-30|kt90,0,0|kp60,0,0
vt62,0,10|vp62,0,-10|kt28,0,0|kp28,0,0|ht88,0,0|hp88,0,0|gt-15,0,0|gp-15,0,0
vt62,0,10|vp75,0,-28|kt28,0,0|kp45,0,0|ht88,0,0|hp88,0,0|gt-15,0,0|gp-15,0,0
vt75,0,20|vp95,0,-10|kt70,0,0|kp50,0,0
vt75,0,30|vp75,0,-30|kt70,0,0|kp70,0,0
vt75,0,35|vp75,0,-35|kt30,0,0|kp30,0,0
vt80,0,30|vp80,0,-30|kt110,0,0|kp110,0,0
vt80,0,35|vp80,0,-35|kt60,0,0|kp60,0,0
vt80,0,8|vp80,0,-8|kt30,0,0|kp30,0,0
vt85,0,0|vp85,0,0
vt90,0,0|vp90,0,0
vt90,0,30|vp90,0,-30|kt110,0,0|kp110,0,0
]]
local SUA_TAY: { [string]: string } = {}
local function suaTayCua(ma: string): string
	local khoa = KHOA_TAY:split("\n")
	local kq = {}
	for n, v in (SUA_TAY[ma] or ""):gmatch("(%d+)=([^\n]+)") do
		table.insert(kq, khoa[tonumber(n) :: number] .. "=" .. v)
	end
	return table.concat(kq, "\n")
end
local function apVo(m: Model, d: any)
	local hrp = m:FindFirstChild("HumanoidRootPart") :: BasePart
	-- đọc đủ lưới trước rồi mới đụng vào thân: thiếu file thì giữ nguyên thân Roblox, không để nhân vật cụt tay chân
	local luoi = {}
	for _, x in d.manh do
		local mp = AssetService:CreateMeshPartAsync(Content.fromUri(x.tep), { CollisionFidelity = Enum.CollisionFidelity.Box })
		mp.Name = "Vo_" .. x.g
		mp.Size = mp.MeshSize
		mp.Color = Color3.new(1, 1, 1)
		mp.TextureID = d.anh
		mp.Material = Enum.Material.Plastic
		mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
		mp.Massless = true
		luoi[x.g] = { mp, Vector3.new(x.tam[1], x.tam[2], x.tam[3]) }
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum.AutomaticScalingEnabled = false
		end)
	end
	-- tam[p]: tâm bộ phận p lúc đứng nghỉ, tính theo HumanoidRootPart
	local tam: { [string]: Vector3 } = { HumanoidRootPart = Vector3.zero }
	for _, k in KHOP_VO do
		local con, cha, ten = k[1], k[2], k[3] .. "RigAttachment"
		local pc = m:FindFirstChild(con) :: BasePart
		local ac = pc:FindFirstChild(ten) :: Attachment
		local acha = (m:FindFirstChild(cha) :: BasePart):FindFirstChild(ten) :: Attachment
		local v = d.khop[con]
		local p = Vector3.new(v[1], v[2], v[3])
		tam[con] = p - ac.Position
		-- điểm khớp RIÊNG: sửa thẳng điểm gốc thì Humanoid tự chỉnh cỡ sẽ đưa về chỗ cũ (tay thụt vào thân)
		local moi = acha:Clone()
		moi.Name = "Vo_" .. ten
		local goc = moi:FindFirstChild("OriginalPosition")
		if goc then
			goc:Destroy()
		end
		moi.Position = p - tam[cha]
		moi.Parent = acha.Parent
		for _, j in m:GetDescendants() do
			if j:IsA("Constraint") then
				if j.Attachment0 == acha and j.Attachment1 == ac then
					j.Attachment0 = moi
				elseif j.Attachment1 == acha and j.Attachment0 == ac then
					j.Attachment1 = moi
				end
			elseif j:IsA("Motor6D") and j.Name == k[3] then
				j.C0 = CFrame.new(p - tam[cha]) * j.C0.Rotation
			end
		end
	end
	for g, x in luoi do
		local ten = if g == "PhuDau" then "Head" else g
		local p = m:FindFirstChild(ten) :: BasePart
		local mp: MeshPart = x[1]
		local w = Instance.new("Weld")
		w.Part0 = p
		w.Part1 = mp
		w.C0 = CFrame.new(x[2] - tam[ten])
		w.Parent = mp
		mp.CFrame = p.CFrame * w.C0
		mp.Parent = m
	end
	for ten in THAN do
		local p = m:FindFirstChild(ten)
		if ten ~= "Head" and p and p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
	m:SetAttribute("PH_SuaTay", suaTayCua(d.ma))
	m:SetAttribute("PH_MaVo", d.ma) -- HanhDong dùng để lấy đúng dáng khoanh tay của bộ này
	m:SetAttribute("MoHinh3D_DaDung", true)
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
	if d.vo then
		apVo(m, d)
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

-- dựng cho mọi diễn viên có mô hình 3D (chi: chỉ các tên này); trả về số diễn viên đã dựng
function M.apDung(thuMuc: Instance?, chi: { string }?): number
	local so = 0
	if not thuMuc then
		return 0
	end
	local hong = {}
	local loiDau = nil
	for _, m in thuMuc:GetChildren() do
		if m:IsA("Model") and m:FindFirstChild("MoHinh3D") and (not chi or table.find(chi, m.Name)) then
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
