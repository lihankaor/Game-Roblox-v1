-- DungAvatar: thay than 6 dien vien bang avatar R15 cat tu mau Sketchfab (tach_r15.py -> avatar_moi.glb).
-- Nguoi dung nhap avatar_moi.glb bang File > Import 3D (World Forward = Front). Doan nay:
--   1) sao luu dien vien cu vao ServerStorage.SaoLuu_NhanVat_<gio>
--   2) giu Humanoid, HumanoidRootPart, BieuCam, thuoc tinh; bo than / phu kien / quan ao cu
--   3) dat 15 bo phan moi (MeshPart nhap vao, ten "<NV>__<BoPhan>__than1"), Motor6D dung khop tach_r15 tinh,
--      phu kien han vao bo phan; giu nguyen vi tri dung + huong cua nhan vat cu.
-- Tham so: RIG (bang tu rig.json) do tool chen vao cho __RIG_JSON__.
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local RIG = HttpService:JSONDecode([==[__RIG_JSON__]==])

local KHOP = {
	-- ten Motor6D, bo phan cha, bo phan con
	{ "Root", "HumanoidRootPart", "LowerTorso" },
	{ "Waist", "LowerTorso", "UpperTorso" },
	{ "Neck", "UpperTorso", "Head" },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm" },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm" },
	{ "LeftWrist", "LeftLowerArm", "LeftHand" },
	{ "RightShoulder", "UpperTorso", "RightUpperArm" },
	{ "RightElbow", "RightUpperArm", "RightLowerArm" },
	{ "RightWrist", "RightLowerArm", "RightHand" },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg" },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot" },
	{ "RightHip", "LowerTorso", "RightUpperLeg" },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg" },
	{ "RightAnkle", "RightLowerLeg", "RightFoot" },
}

local function v3(t)
	return Vector3.new(t[1], t[2], t[3])
end

-- tim cac MeshPart da nhap: ten nut GLB "<NV>__<BoPhan>__<loai>"
local function timManh()
	local ds = {}
	for _, d in workspace:GetDescendants() do
		if d:IsA("MeshPart") and string.find(d.Name, "__", 1, true) and not d:FindFirstAncestor("DienVien") then
			ds[d.Name] = d
		end
	end
	return ds
end

local function chieuCaoCu(m: Model): number
	local lo, hi = math.huge, -math.huge
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			lo = math.min(lo, p.Position.Y - p.Size.Y / 2)
			hi = math.max(hi, p.Position.Y + p.Size.Y / 2)
		end
	end
	return hi - lo, lo
end

local M = {}

-- kiem tra huong sau khi nhap: tay trai phai nam ben -X (Roblox) so voi tay phai trong cung 1 nhan vat
function M.kiemTra()
	local manh = timManh()
	local kq = {}
	for nv in RIG do
		local l, r = manh[nv .. "__LeftHand__than1"], manh[nv .. "__RightHand__than1"]
		local h = manh[nv .. "__Head__than1"]
		if not (l and r and h) then
			table.insert(kq, nv .. ": thieu manh (chua nhap?)")
		else
			local dx = l.Position - r.Position
			table.insert(kq, string.format("%s: trai-phai=(%.2f, %.2f) dau.Size=%s", nv, dx.X, dx.Z, tostring(h.Size)))
		end
	end
	return table.concat(kq, "\n")
end

function M.dung(chiNV: { string }?)
	local manh = timManh()
	local dienVien = workspace:FindFirstChild("DienVien") or workspace
	local saoLuu = Instance.new("Folder")
	saoLuu.Name = "SaoLuu_NhanVat_" .. os.date("%Y%m%d_%H%M%S")
	saoLuu.Parent = ServerStorage
	local bao = {}
	for nv, info in RIG do
		if chiNV and not table.find(chiNV, nv) then
			continue
		end
		local m = dienVien:FindFirstChild(nv)
		if not m then
			-- nhan vat moi them vao kho (vd Webby): nhan ban 1 dien vien co san lam khung, than cu se bi thay ngay ben duoi
			local mau
			for _, c in dienVien:GetChildren() do
				if c:IsA("Model") and RIG[c.Name] and c:FindFirstChild("HumanoidRootPart") and c:FindFirstChildOfClass("Humanoid") then
					mau = c
					break
				end
			end
			if not mau then
				table.insert(bao, nv .. ": khong thay dien vien (va khong co dien vien mau de nhan ban)")
				continue
			end
			m = mau:Clone()
			m.Name = nv
			m:PivotTo(mau:GetPivot() * CFrame.new(6, 0, 0))
			m.Parent = dienVien
			table.insert(bao, nv .. ": tao moi tu " .. mau.Name)
		end
		local hrp = m:FindFirstChild("HumanoidRootPart") :: BasePart
		local hum = m:FindFirstChildOfClass("Humanoid")
		if not (hrp and hum) then
			table.insert(bao, nv .. ": thieu HumanoidRootPart/Humanoid")
			continue
		end
		-- kiem du manh truoc khi dong vao nhan vat cu
		local thieu = {}
		for _, mi in info.manh do
			if not manh[mi.ten] then
				table.insert(thieu, mi.ten)
			end
		end
		if #thieu > 0 then
			table.insert(bao, nv .. ": thieu " .. #thieu .. " manh, bo qua (" .. thieu[1] .. ")")
			continue
		end
		m:Clone().Parent = saoLuu

		local cao, day = chieuCaoCu(m)
		local k = math.clamp(cao / 5.0, 0.7, 1.6)
		-- goc dat: diem duoi chan, huong theo HRP cu
		local _, ry, _ = hrp.CFrame:ToOrientation()
		local goc = CFrame.new(hrp.Position.X, day, hrp.Position.Z) * CFrame.fromOrientation(0, ry, 0)

		-- bo than cu
		for _, c in m:GetChildren() do
			if (c:IsA("BasePart") and c ~= hrp) or c:IsA("Accessory") or c:IsA("Clothing") or c:IsA("ShirtGraphic")
				or c:IsA("BodyColors") or c:IsA("CharacterMesh") then
				c:Destroy()
			end
		end
		for _, d in hrp:GetChildren() do
			if d:IsA("Motor6D") then
				d:Destroy()
			end
		end
		local hd = hum:FindFirstChildOfClass("HumanoidDescription")
		if hd then
			hd:Destroy()
		end

		-- ty le: MeshPart nhap vao co the bi doi don vi -> lay theo dau
		local mau = manh[nv .. "__Head__than1"]
		local kNhap = 1
		for _, mi in info.manh do
			if mi.ten == nv .. "__Head__than1" then
				kNhap = (mi.co[2] * k) / mau.Size.Y
			end
		end

		local boPhan = {}
		for _, mi in info.manh do
			local p = manh[mi.ten]
			p.Size = p.Size * kNhap
			p.CFrame = goc * CFrame.new(v3(mi.tam) * k)
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = mi.loai == "than"
			p.CanTouch = false
			p.Massless = true
			p.CastShadow = true
			if mi.loai == "than" and not boPhan[mi.bo_phan] then
				p.Name = mi.bo_phan
				boPhan[mi.bo_phan] = p
			else
				p.Name = mi.bo_phan .. "_" .. (mi.loai == "pk" and "PhuKien" or "Them")
			end
			p.Parent = m
		end
		for _, mi in info.manh do
			local p = manh[mi.ten]
			local cha = boPhan[mi.bo_phan]
			if p ~= cha then
				local w = Instance.new("WeldConstraint")
				w.Part0 = cha
				w.Part1 = p
				w.Parent = p
			end
		end
		boPhan.Head:SetAttribute("GiuTexture", true) -- KhuonMat khong xoa texture da/toc cua dau
		boPhan.LowerTorso.Massless = false

		-- HRP dat tai Root, cao theo hong
		local root = goc * CFrame.new(v3(info.khop.Root) * k)
		hrp.CFrame = root
		hrp.Size = Vector3.new(2, 2, 1) * k
		hrp.Transparency = 1
		hrp.CanCollide = false
		boPhan.HumanoidRootPart = hrp

		for _, j in KHOP do
			local ten, a, b = j[1], j[2], j[3]
			local p0, p1 = boPhan[a], boPhan[b]
			local cf = goc * CFrame.new(v3(info.khop[ten]) * k)
			local mo = Instance.new("Motor6D")
			mo.Name = ten
			mo.Part0 = p0
			mo.Part1 = p1
			mo.C0 = p0.CFrame:Inverse() * cf
			mo.C1 = p1.CFrame:Inverse() * cf
			mo.Parent = p1
		end
		-- chan cham dat: HipHeight = do cao HRP day so voi day chan
		hum.HipHeight = math.max(0, (root.Position.Y - hrp.Size.Y / 2) - day)
		hum.RigType = Enum.HumanoidRigType.R15
		hum.AutomaticScalingEnabled = false
		m.PrimaryPart = hrp
		m:SetAttribute("AvatarNguon", info.nguon)
		table.insert(bao, string.format("%s: xong (%d manh, k=%.2f)", nv, #info.manh, k))
	end
	-- don mo hinh nhap (chi con vo rong)
	for _, d in workspace:GetChildren() do
		if d:IsA("Model") and d.Name ~= "DienVien" and #d:GetDescendants() == 0 then
			d:Destroy()
		end
	end
	return saoLuu:GetFullName() .. "\n" .. table.concat(bao, "\n")
end

return M
