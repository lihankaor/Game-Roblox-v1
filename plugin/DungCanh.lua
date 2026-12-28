-- DungCanh: dựng bối cảnh trong Studio từ bản vẽ JSON do tool Phim Huyền tạo (boi_canh/*.json).
-- Plugin "Nạp phim" nhận mã này kèm gói dữ liệu, require rồi gọi M.dung(dsBanVe, dsTenNhanVat).
-- Mỗi bối cảnh là 1 Model trong workspace có thuộc tính BoiCanh = tên (DaoDien tìm theo tên này),
-- thư mục Moc (nơi chốn), XuatPhat (chỗ đứng đầu cảnh), DoVat (đồ cầm được).
local M = {}

local NEN_Y = 1 -- mặt đất: chân nhân vật đứng ở Y = 1 (giống phòng học)
local GOC_X, CACH = 2600, 2200 -- bối cảnh tự dựng nằm xa khu vách đá và phòng học
local PHIEN_BAN = "2" -- đổi khi cách dựng đổi: bối cảnh cũ sẽ được dựng lại

local MAU = {
	trang = Color3.fromRGB(242, 242, 238), den = Color3.fromRGB(32, 32, 36), xam = Color3.fromRGB(150, 152, 156),
	xam_dam = Color3.fromRGB(80, 82, 88), ["do"] = Color3.fromRGB(214, 52, 48), cam = Color3.fromRGB(240, 130, 40),
	vang = Color3.fromRGB(250, 200, 40), xanh_la = Color3.fromRGB(80, 170, 70), xanh_la_dam = Color3.fromRGB(40, 110, 45),
	xanh_duong = Color3.fromRGB(50, 110, 200), xanh_nhat = Color3.fromRGB(150, 205, 235), nau = Color3.fromRGB(120, 80, 50),
	nau_nhat = Color3.fromRGB(180, 135, 90), kem = Color3.fromRGB(240, 225, 190), hong = Color3.fromRGB(240, 140, 170),
	tim = Color3.fromRGB(140, 90, 190), be = Color3.fromRGB(215, 195, 160),
}
local function mau(s: any, mac: Color3): Color3
	if type(s) == "string" and s ~= "" then
		if MAU[s] then
			return MAU[s]
		end
		local h = s:match("^#(%x%x%x%x%x%x)$")
		if h then
			return Color3.fromHex(h)
		end
	end
	return mac
end

local NEN = {
	co = { Enum.Material.Grass, Color3.fromRGB(96, 160, 72) },
	nhua = { Enum.Material.Asphalt, Color3.fromRGB(80, 82, 86) },
	be_tong = { Enum.Material.Concrete, Color3.fromRGB(175, 175, 170) },
	go = { Enum.Material.WoodPlanks, Color3.fromRGB(170, 125, 80) },
	cat = { Enum.Material.Sand, Color3.fromRGB(225, 205, 150) },
	tuyet = { Enum.Material.Snow, Color3.fromRGB(240, 245, 250) },
	gach = { Enum.Material.Brick, Color3.fromRGB(175, 95, 75) },
	da = { Enum.Material.Slate, Color3.fromRGB(130, 130, 132) },
}

---------------------------------------------------------------- khối cơ bản
local canh: Model -- bối cảnh đang dựng
local G: CFrame -- gốc toạ độ của bối cảnh
local san: { BasePart } = {} -- các mặt đứng được (để đặt nơi chốn đúng độ cao)
local soKhoi = 0
local rnd = Random.new(1)

local function khoi(cha: Instance, ten: string, size: Vector3, cf: CFrame, color: Color3, vl: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = ten
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = vl or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = cha
	soKhoi += 1
	if soKhoi % 200 == 0 then
		task.wait()
	end
	return p
end
local function tru(cha: Instance, ten: string, dai: number, dk: number, cf: CFrame, color: Color3, vl: Enum.Material?): Part
	-- hình trụ: trục dài theo trục X của cf
	local p = khoi(cha, ten, Vector3.new(dai, dk, dk), cf, color, vl)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local DUNG = CFrame.Angles(0, 0, math.pi / 2) -- xoay trụ cho đứng thẳng
local function truDung(cha, ten, cao, dk, viTri: Vector3, color, vl)
	return tru(cha, ten, cao, dk, CFrame.new(viTri + Vector3.new(0, cao / 2, 0)) * DUNG, color, vl)
end
local function cau(cha, ten, dk: number, viTri: Vector3, color, vl)
	local p = khoi(cha, ten, Vector3.new(dk, dk, dk), CFrame.new(viTri), color, vl)
	p.Shape = Enum.PartType.Ball
	return p
end
local function chu(p: BasePart, mat: Enum.NormalId, text: string, mauChu: Color3, nen: Color3?)
	local g = Instance.new("SurfaceGui")
	g.Face = mat
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 0.4
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = if nen then 0 else 1
	t.BackgroundColor3 = nen or Color3.new(1, 1, 1)
	t.BorderSizePixel = 0
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = mauChu
	local dem = Instance.new("UIPadding")
	dem.PaddingLeft, dem.PaddingRight = UDim.new(0.05, 0), UDim.new(0.05, 0)
	dem.PaddingTop, dem.PaddingBottom = UDim.new(0.1, 0), UDim.new(0.1, 0)
	dem.Parent = t
	t.Parent = g
	g.Parent = p
end
-- chữ ở cả hai mặt (mặt quay ra camera là +Z cục bộ = NormalId.Back)
local function chuHaiMat(p, text, mauChu, nen)
	chu(p, Enum.NormalId.Back, text, mauChu, nen)
	chu(p, Enum.NormalId.Front, text, mauChu, nen)
end

local function diem(o): Vector3
	return Vector3.new(o[1] or 0, 0, o[2] or 0)
end
-- khung toạ độ của vật đặt tại điểm: gốc ở mặt đất, +Z cục bộ quay ra phía camera
local function cfDiem(v): CFrame
	local o = diem(v.o)
	return G * CFrame.new(o.X, NEN_Y, o.Z) * CFrame.Angles(0, math.rad(v.xoay or 0), 0)
end
-- khung của đoạn tu -> den: gốc ở giữa đoạn trên mặt đất, trục Z dọc theo đoạn
local function cfDoan(v): (CFrame, number)
	local a = (G * CFrame.new(diem(v.tu) + Vector3.new(0, NEN_Y, 0))).Position
	local b = (G * CFrame.new(diem(v.den) + Vector3.new(0, NEN_Y, 0))).Position
	return CFrame.lookAt((a + b) / 2, b), (b - a).Magnitude
end

---------------------------------------------------------------- vật theo đoạn
local VAT: { [string]: (Instance, any) -> () } = {}

VAT.duong = function(cha, v)
	local cf, dai = cfDoan(v)
	local r = v.rong or 18
	local m = khoi(cha, "Duong", Vector3.new(r, 0.3, dai), cf * CFrame.new(0, -0.09, 0), Color3.fromRGB(62, 64, 68), Enum.Material.Asphalt)
	table.insert(san, m)
	for _, ben in { -1, 1 } do
		khoi(cha, "VachLe", Vector3.new(0.35, 0.05, dai), cf * CFrame.new(ben * (r / 2 - 0.9), 0.08, 0), MAU.trang)
	end
	local n = math.floor(dai / 9)
	for i = 0, n - 1 do
		khoi(cha, "VachGiua", Vector3.new(0.45, 0.05, 4), cf * CFrame.new(0, 0.08, -dai / 2 + 4.5 + i * 9), MAU.vang)
	end
end

VAT.via_he = function(cha, v)
	local cf, dai = cfDoan(v)
	local r = v.rong or 6
	local m = khoi(cha, "ViaHe", Vector3.new(r, 0.5, dai), cf * CFrame.new(0, -0.05, 0), Color3.fromRGB(196, 192, 184), Enum.Material.Concrete)
	table.insert(san, m)
	for _, ben in { -1, 1 } do
		khoi(cha, "BoVia", Vector3.new(0.5, 0.55, dai), cf * CFrame.new(ben * (r / 2 - 0.25), -0.02, 0), Color3.fromRGB(150, 148, 142), Enum.Material.Concrete)
	end
end

VAT.vach = function(cha, v)
	local cf, dai = cfDoan(v)
	local r = v.rong or 2
	local y = 0.14
	if v.kieu == "ca_ro" then
		local o = math.max(r / 2, 1)
		local n = math.max(1, math.floor(dai / o))
		for i = 0, n - 1 do
			for j = 0, 1 do
				local den = (i + j) % 2 == 0
				khoi(cha, "CaRo", Vector3.new(o, 0.06, dai / n), cf * CFrame.new((j - 0.5) * o, y, -dai / 2 + (i + 0.5) * dai / n),
					if den then MAU.den else MAU.trang)
			end
		end
	else
		local p = khoi(cha, "Vach", Vector3.new(r, 0.06, dai), cf * CFrame.new(0, y, 0), mau(v.mau, MAU.trang))
		if v.chu and v.chu ~= "" then
			-- chữ sơn bên cạnh vạch, đọc được từ phía camera
			local bang = khoi(cha, "ChuVach", Vector3.new(math.min(dai, 3 + #v.chu * 1.1), 0.05, 3.2),
				CFrame.new((cf * CFrame.new(0, y, 0)).Position + Vector3.new(0, 0, r / 2 + 2.2)), MAU.trang)
			bang.Transparency = 1
			chu(bang, Enum.NormalId.Top, v.chu, mau(v.mau, MAU.trang))
		end
	end
end

VAT.tuong = function(cha, v)
	local cf, dai = cfDoan(v)
	local c = v.cao or 8
	local mm = mau(v.mau, MAU.kem)
	khoi(cha, "Tuong", Vector3.new(0.9, c, dai), cf * CFrame.new(0, c / 2, 0), mm, Enum.Material.Concrete)
	khoi(cha, "DinhTuong", Vector3.new(1.3, 0.5, dai + 0.4), cf * CFrame.new(0, c + 0.25, 0), mm:Lerp(MAU.den, 0.25))
end

VAT.hang_rao = function(cha, v)
	local cf, dai = cfDoan(v)
	local c = v.cao or 4
	local mm = mau(v.mau, MAU.nau_nhat)
	local n = math.max(1, math.floor(dai / 4))
	for i = 0, n do
		khoi(cha, "CotRao", Vector3.new(0.5, c, 0.5), cf * CFrame.new(0, c / 2, -dai / 2 + i * dai / n), mm, Enum.Material.Wood)
	end
	for _, h in { 0.4, 0.8 } do
		khoi(cha, "ThanhRao", Vector3.new(0.25, 0.4, dai), cf * CFrame.new(0, c * h, 0), mm, Enum.Material.Wood)
	end
end

VAT.rao_mem = function(cha, v)
	local cf, dai = cfDoan(v)
	local c = v.cao or 3
	local n = math.max(1, math.ceil(dai / 3))
	for i = 0, n - 1 do
		khoi(cha, "RaoMem", Vector3.new(1.4, c, dai / n - 0.1), cf * CFrame.new(0, c / 2, -dai / 2 + (i + 0.5) * dai / n),
			if i % 2 == 0 then MAU["do"] else MAU.trang, Enum.Material.Fabric)
	end
end

---------------------------------------------------------------- vật đặt tại điểm
VAT.nha = function(cha, v)
	local cf = cfDiem(v)
	local w, d, h = v.rong or 24, v.sau or 18, v.cao or 20
	local mm = mau(v.mau, MAU.kem)
	local m = Instance.new("Model")
	m.Name = "Nha"
	m.Parent = cha
	khoi(m, "Than", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, 0), mm, Enum.Material.Concrete)
	khoi(m, "Mai", Vector3.new(w + 1.5, 1, d + 1.5), cf * CFrame.new(0, h + 0.5, 0), mm:Lerp(MAU.den, 0.35))
	local tang = math.max(1, math.floor(h / 9))
	local cot = math.max(1, math.floor(w / 7))
	local cao1 = h / tang
	for t = 1, tang do
		for c = 1, cot do
			local x = -w / 2 + (c - 0.5) * w / cot
			local giua = cot % 2 == 1 and c == (cot + 1) / 2 or cot % 2 == 0 and math.abs(x) < w / cot * 0.6
			if t == 1 and giua then
				continue -- chỗ cửa ra vào
			end
			local y = (t - 1) * cao1 + math.min(cao1 * 0.55, 5.2)
			khoi(m, "CuaSo", Vector3.new(3.4, 3.6, 0.3), cf * CFrame.new(x, y, d / 2 + 0.1), MAU.xanh_nhat, Enum.Material.Glass)
			khoi(m, "BauCuaSo", Vector3.new(3.9, 0.35, 0.6), cf * CFrame.new(x, y - 1.9, d / 2 + 0.2), MAU.trang)
		end
	end
	khoi(m, "CuaRaVao", Vector3.new(4.4, 7, 0.3), cf * CFrame.new(0, 3.5, d / 2 + 0.1), MAU.nau)
	khoi(m, "MaiHien", Vector3.new(math.min(w - 2, 10), 0.3, 3), cf * CFrame.new(0, 7.8, d / 2 + 1.5), mau(v.mau, MAU["do"]):Lerp(MAU["do"], 0.6))
	if v.chu and v.chu ~= "" then
		local y = if h >= 12 then 9.8 else h + 1.9
		local b = khoi(m, "Bien", Vector3.new(math.min(w - 2, 3 + #v.chu * 1.3), 2.8, 0.4), cf * CFrame.new(0, y, d / 2 + 0.3), MAU["do"])
		chu(b, Enum.NormalId.Back, v.chu, MAU.trang)
	end
end

VAT.chot = function(cha, v)
	local cf = cfDiem(v)
	local mm = mau(v.mau, MAU.xanh_duong)
	local m = Instance.new("Model")
	m.Name = "Chot"
	m.Parent = cha
	khoi(m, "Than", Vector3.new(6, 7.5, 6), cf * CFrame.new(0, 3.75, 0), MAU.trang)
	khoi(m, "Soc", Vector3.new(6.05, 1.2, 6.05), cf * CFrame.new(0, 2.2, 0), mm)
	khoi(m, "Kinh", Vector3.new(4.4, 2.6, 0.3), cf * CFrame.new(0, 5, 3.05), MAU.xanh_nhat, Enum.Material.Glass)
	khoi(m, "Mai", Vector3.new(7.6, 0.6, 7.6), cf * CFrame.new(0, 7.8, 0), mm)
	local b = khoi(m, "Bien", Vector3.new(7, 1.6, 0.3), cf * CFrame.new(0, 9, 0), mm)
	chuHaiMat(b, v.chu or "CHỐT", MAU.trang)
	cau(m, "Den", 0.9, (cf * CFrame.new(0, 10.2, 0)).Position, MAU["do"], Enum.Material.Neon)
end

VAT.cay = function(cha, v)
	local o = (cfDiem(v)).Position
	local h = (v.cao or 9) * rnd:NextNumber(0.85, 1.2)
	local m = Instance.new("Model")
	m.Name = "Cay"
	m.Parent = cha
	truDung(m, "Than", h, 1.4, o, MAU.nau, Enum.Material.Wood)
	local la = MAU.xanh_la:Lerp(MAU.xanh_la_dam, rnd:NextNumber(0, 0.7))
	cau(m, "La", h * 0.75, o + Vector3.new(0, h, 0), la, Enum.Material.Grass)
	for i = 1, 2 do
		local g = rnd:NextNumber(0, math.pi * 2)
		cau(m, "La", h * 0.55, o + Vector3.new(math.cos(g) * h * 0.3, h * 0.82, math.sin(g) * h * 0.3), la:Lerp(MAU.vang, 0.08), Enum.Material.Grass)
	end
end

VAT.bui = function(cha, v)
	local o = (cfDiem(v)).Position
	for i = 1, 3 do
		cau(cha, "Bui", rnd:NextNumber(2.6, 3.8), o + Vector3.new(rnd:NextNumber(-1.5, 1.5), 1.2, rnd:NextNumber(-1, 1)),
			MAU.xanh_la:Lerp(MAU.xanh_la_dam, rnd:NextNumber(0.2, 0.8)), Enum.Material.Grass)
	end
end

VAT.hoa = function(cha, v)
	local cf = cfDiem(v)
	local w, d = v.rong or 6, v.sau or 3
	khoi(cha, "BonHoa", Vector3.new(w, 1, d), cf * CFrame.new(0, 0.5, 0), MAU.nau_nhat, Enum.Material.Brick)
	local ds = { MAU["do"], MAU.vang, MAU.hong, MAU.tim, MAU.trang, MAU.cam }
	for i = 1, math.floor(w * d / 2) do
		cau(cha, "Hoa", 0.9, (cf * CFrame.new(rnd:NextNumber(-w / 2 + 0.5, w / 2 - 0.5), 1.3, rnd:NextNumber(-d / 2 + 0.5, d / 2 - 0.5))).Position,
			ds[rnd:NextInteger(1, #ds)])
	end
end

VAT.da = function(cha, v)
	local s = v.rong or rnd:NextNumber(3, 5)
	local p = khoi(cha, "Da", Vector3.new(s, s * 0.7, s * 0.9), cfDiem(v) * CFrame.new(0, s * 0.25, 0)
		* CFrame.Angles(rnd:NextNumber(-0.3, 0.3), rnd:NextNumber(0, 6), rnd:NextNumber(-0.3, 0.3)), MAU.xam, Enum.Material.Slate)
	p.Shape = Enum.PartType.Block
end

VAT.ho_nuoc = function(cha, v)
	local cf = cfDiem(v)
	local w, d = v.rong or 20, v.sau or 12
	khoi(cha, "BoHo", Vector3.new(w + 2, 0.5, d + 2), cf * CFrame.new(0, 0.1, 0), MAU.xam, Enum.Material.Slate)
	local n = khoi(cha, "Nuoc", Vector3.new(w, 0.2, d), cf * CFrame.new(0, 0.3, 0), Color3.fromRGB(70, 150, 210), Enum.Material.Glass)
	n.Transparency = 0.15
	n.Reflectance = 0.2
end

VAT.cot_den = function(cha, v)
	local cf = cfDiem(v)
	local m = Instance.new("Model")
	m.Name = "CotDen"
	m.Parent = cha
	truDung(m, "Cot", 14, 0.6, cf.Position, MAU.xam_dam, Enum.Material.Metal)
	khoi(m, "Tay", Vector3.new(0.4, 0.4, 3), cf * CFrame.new(0, 13.8, 1.3), MAU.xam_dam, Enum.Material.Metal)
	local den = khoi(m, "Den", Vector3.new(1.4, 0.5, 1.4), cf * CFrame.new(0, 13.4, 2.6), Color3.fromRGB(255, 240, 200), Enum.Material.Neon)
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Bottom
	l.Range = 28
	l.Brightness = 1.5
	l.Color = Color3.fromRGB(255, 225, 170)
	l.Parent = den
end

VAT.den_giao_thong = function(cha, v)
	local cf = cfDiem(v)
	local m = Instance.new("Model")
	m.Name = "DenGiaoThong"
	m.Parent = cha
	truDung(m, "Cot", 10, 0.5, cf.Position, MAU.xam_dam, Enum.Material.Metal)
	khoi(m, "Hop", Vector3.new(1.6, 4.4, 1.2), cf * CFrame.new(0, 11.6, 0), MAU.den)
	for i, c in { MAU["do"], MAU.vang, MAU.xanh_la } do
		cau(m, "Den", 1, (cf * CFrame.new(0, 13 - (i - 1) * 1.4, 0.55)).Position, c, Enum.Material.Neon)
	end
end

VAT.bien = function(cha, v)
	local cf = cfDiem(v)
	local m = Instance.new("Model")
	m.Name = "Bien"
	m.Parent = cha
	local text = v.chu or ""
	if v.kieu == "cam" then
		truDung(m, "Cot", 7.5, 0.35, cf.Position, MAU.xam, Enum.Material.Metal)
		tru(m, "VienDo", 0.3, 3.8, cf * CFrame.new(0, 8.4, 0.25) * CFrame.Angles(0, math.pi / 2, 0), MAU["do"])
		tru(m, "LongTrang", 0.32, 3, cf * CFrame.new(0, 8.4, 0.27) * CFrame.Angles(0, math.pi / 2, 0), MAU.trang)
		khoi(m, "Gach", Vector3.new(3.2, 0.45, 0.36), cf * CFrame.new(0, 8.4, 0.3) * CFrame.Angles(0, 0, math.rad(-45)), MAU["do"])
		if text ~= "" then
			local b = khoi(m, "Chu", Vector3.new(math.max(4, #text * 0.55), 1.5, 0.25), cf * CFrame.new(0, 5.6, 0.2), MAU.trang)
			chuHaiMat(b, text, MAU["do"])
		end
	else
		truDung(m, "Cot", 6.5, 0.35, cf.Position, MAU.xam, Enum.Material.Metal)
		local b = khoi(m, "Bang", Vector3.new(math.clamp(#text * 0.55, 4, 12), 2.2, 0.3), cf * CFrame.new(0, 6.8, 0.2), mau(v.mau, MAU.xanh_duong))
		chuHaiMat(b, text, MAU.trang)
	end
end

VAT.coc = function(cha, v)
	local p = cfDiem(v).Position
	khoi(cha, "DeCoc", Vector3.new(2, 0.3, 2), CFrame.new(p + Vector3.new(0, 0.15, 0)), MAU.den)
	truDung(cha, "Coc", 1.1, 1.5, p + Vector3.new(0, 0.3, 0), MAU.cam)
	truDung(cha, "Coc", 0.5, 1.15, p + Vector3.new(0, 1.4, 0), MAU.trang)
	truDung(cha, "Coc", 0.7, 0.8, p + Vector3.new(0, 1.9, 0), MAU.cam)
end

VAT.ghe = function(cha, v)
	local cf = cfDiem(v)
	khoi(cha, "MatGhe", Vector3.new(5, 0.4, 1.6), cf * CFrame.new(0, 1.7, 0), MAU.nau_nhat, Enum.Material.Wood)
	khoi(cha, "TuaGhe", Vector3.new(5, 1.6, 0.3), cf * CFrame.new(0, 2.8, -0.75), MAU.nau_nhat, Enum.Material.Wood)
	for _, x in { -2.1, 2.1 } do
		khoi(cha, "ChanGhe", Vector3.new(0.3, 1.6, 1.4), cf * CFrame.new(x, 0.8, 0), MAU.xam_dam, Enum.Material.Metal)
	end
end

VAT.ban = function(cha, v)
	local cf = cfDiem(v)
	local w, d = v.rong or 6, v.sau or 3.5
	local mm = mau(v.mau, MAU.nau_nhat)
	local mat = khoi(cha, "MatBan", Vector3.new(w, 0.4, d), cf * CFrame.new(0, 3, 0), mm, Enum.Material.Wood)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			khoi(cha, "ChanBan", Vector3.new(0.4, 2.8, 0.4), cf * CFrame.new(x * (w / 2 - 0.4), 1.4, z * (d / 2 - 0.4)), mm:Lerp(MAU.den, 0.3))
		end
	end
	if v.chu and v.chu ~= "" then
		local b = khoi(cha, "BienBan", Vector3.new(math.min(w, 2 + #v.chu * 0.5), 1, 0.2), cf * CFrame.new(0, 2.2, d / 2 + 0.1), MAU.trang)
		chu(b, Enum.NormalId.Back, v.chu, MAU.den)
	end
	return mat
end

VAT.thung_rac = function(cha, v)
	local p = cfDiem(v).Position
	truDung(cha, "ThungRac", 3, 2, p, MAU.xanh_la_dam)
	truDung(cha, "NapThung", 0.3, 2.2, p + Vector3.new(0, 3, 0), MAU.xam_dam)
end

VAT.xe = function(cha, v)
	local cf = cfDiem(v)
	local mm = mau(v.mau, MAU["do"])
	local m = Instance.new("Model")
	m.Name = "Xe"
	m.Parent = cha
	khoi(m, "Than", Vector3.new(4.6, 1.8, 9), cf * CFrame.new(0, 1.9, 0), mm)
	khoi(m, "Ca bin", Vector3.new(4.2, 1.6, 4.8), cf * CFrame.new(0, 3.6, -0.6), Color3.fromRGB(60, 80, 100), Enum.Material.Glass)
	khoi(m, "MuiCabin", Vector3.new(4.3, 0.25, 4.9), cf * CFrame.new(0, 4.5, -0.6), mm)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			tru(m, "Banh", 0.8, 2, cf * CFrame.new(x * 2.3, 1, z * 3), MAU.den)
		end
		khoi(m, "DenPha", Vector3.new(0.9, 0.5, 0.2), cf * CFrame.new(x * 1.5, 2.2, 4.55), Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	end
end

VAT.khan_dai = function(cha, v)
	local cf = cfDiem(v)
	local w = v.rong or 30
	local mm = mau(v.mau, MAU.xanh_duong)
	for i = 1, 4 do
		local p = khoi(cha, "BacKhanDai", Vector3.new(w, 1.3 * i, 3), cf * CFrame.new(0, 0.65 * i, -(i - 1) * 3),
			if i % 2 == 0 then mm else mm:Lerp(MAU.trang, 0.35), Enum.Material.SmoothPlastic)
		table.insert(san, p)
	end
	khoi(cha, "LanCan", Vector3.new(w, 1.2, 0.3), cf * CFrame.new(0, 5.2 + 0.6, -10.4), MAU.xam_dam, Enum.Material.Metal)
	if v.chu and v.chu ~= "" then
		local b = khoi(cha, "BangKhanDai", Vector3.new(math.min(w, 4 + #v.chu), 2.4, 0.3), cf * CFrame.new(0, 8, -10.6), MAU.trang)
		chu(b, Enum.NormalId.Back, v.chu, mm)
	end
end

VAT.san_khau = function(cha, v)
	local cf = cfDiem(v)
	local w, d = v.rong or 20, v.sau or 12
	local p = khoi(cha, "SanKhau", Vector3.new(w, 2, d), cf * CFrame.new(0, 1, 0), MAU.nau_nhat, Enum.Material.WoodPlanks)
	table.insert(san, p)
	khoi(cha, "VienSanKhau", Vector3.new(w + 0.4, 0.6, d + 0.4), cf * CFrame.new(0, 0.3, 0), mau(v.mau, MAU["do"]))
	khoi(cha, "BacLen", Vector3.new(5, 1, 2), cf * CFrame.new(0, 0.5, d / 2 + 1), MAU.nau_nhat, Enum.Material.WoodPlanks)
end

VAT.co = function(cha, v)
	local cf = cfDiem(v)
	truDung(cha, "CotCo", 14, 0.45, cf.Position, MAU.trang, Enum.Material.Metal)
	local b = khoi(cha, "BangRon", Vector3.new(0.2, 3.2, 6), cf * CFrame.new(0, 11.6, 3), mau(v.mau, MAU["do"]), Enum.Material.Fabric)
	if v.chu and v.chu ~= "" then
		chu(b, Enum.NormalId.Right, v.chu, MAU.trang)
		chu(b, Enum.NormalId.Left, v.chu, MAU.trang)
	end
end

VAT.cong = function(cha, v)
	local cf = cfDiem(v)
	local w, h = v.rong or 24, v.cao or 12
	local mm = mau(v.mau, MAU["do"])
	for _, x in { -1, 1 } do
		khoi(cha, "CotCong", Vector3.new(1.6, h, 1.6), cf * CFrame.new(x * w / 2, h / 2, 0), mm)
	end
	local b = khoi(cha, "BangCong", Vector3.new(w + 2, 3.2, 1.2), cf * CFrame.new(0, h - 1, 0), mm)
	chuHaiMat(b, v.chu or "", MAU.trang)
end

VAT.lop_xe = function(cha, v)
	local p = cfDiem(v).Position
	for i = 0, 2 do
		truDung(cha, "LopXe", 0.95, 3, p + Vector3.new(0, i * 0.95, 0), if i == 1 then MAU.trang else MAU.den)
	end
end

VAT.hop = function(cha, v)
	local cf = cfDiem(v)
	local w, d, h = v.rong or 6, v.sau or 3, v.cao or 3
	local p = khoi(cha, "Hop", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, 0), mau(v.mau, MAU.nau_nhat))
	if v.chu and v.chu ~= "" then
		chu(p, Enum.NormalId.Back, v.chu, MAU.trang)
	end
end

VAT.bang = function(cha, v)
	local cf = cfDiem(v)
	local w = v.rong or 10
	for _, x in { -1, 1 } do
		khoi(cha, "ChanBang", Vector3.new(0.4, 6, 0.4), cf * CFrame.new(x * (w / 2 - 0.8), 3, 0), MAU.xam_dam, Enum.Material.Metal)
	end
	local b = khoi(cha, "Bang", Vector3.new(w, 4.6, 0.4), cf * CFrame.new(0, 5.6, 0.2), mau(v.mau, Color3.fromRGB(40, 90, 60)))
	chuHaiMat(b, v.chu or "", MAU.trang)
end

---------------------------------------------------------------- nền và cảnh xa
local function nen(bv)
	local W, H = bv.kich_thuoc[1], bv.kich_thuoc[2]
	local n = NEN[bv.nen] or NEN.co
	local trong = bv.trong_nha
	local ngoai = khoi(canh, "DatXa", Vector3.new(2048, 2, 2048), G * CFrame.new(0, NEN_Y - 1.05, 0),
		if trong then Color3.fromRGB(96, 160, 72) else NEN.co[2]:Lerp(n[2], 0.25), Enum.Material.Grass)
	table.insert(san, ngoai)
	local trongCanh = khoi(canh, "San", Vector3.new(W, 1, H), G * CFrame.new(0, NEN_Y - 0.5, 0), n[2], n[1])
	table.insert(san, trongCanh)
	local xa = Instance.new("Folder")
	xa.Name = "CanhXa"
	xa.Parent = canh
	if trong then
		local c = 17
		local mt = Color3.fromRGB(240, 228, 200)
		for _, t in { { 0, -H / 2, W, 1 }, { 0, H / 2, W, 1 }, { -W / 2, 0, 1, H }, { W / 2, 0, 1, H } } do
			khoi(xa, "TuongPhong", Vector3.new(t[3], c, t[4]), G * CFrame.new(t[1], NEN_Y + c / 2, t[2]), mt, Enum.Material.Plaster)
		end
		khoi(xa, "Tran", Vector3.new(W, 1, H), G * CFrame.new(0, NEN_Y + c + 0.5, 0), MAU.trang)
		for x = -W / 2 + 12, W / 2 - 12, 18 do
			local d = khoi(xa, "DenTran", Vector3.new(6, 0.3, 1.2), G * CFrame.new(x, NEN_Y + c - 0.2, 0), Color3.fromRGB(255, 250, 235), Enum.Material.Neon)
			local l = Instance.new("PointLight")
			l.Range, l.Brightness = 30, 1.2
			l.Parent = d
		end
		return
	end
	local kieu = bv.xung_quanh or "cay"
	if kieu == "pho" then
		for i = 1, 26 do
			local ben = if i <= 14 then 0 elseif i <= 20 then -1 else 1
			local x, z
			if ben == 0 then
				x, z = -W / 2 - 40 + (i - 1) * (W + 80) / 13, -H / 2 - rnd:NextNumber(35, 110)
			else
				x, z = ben * (W / 2 + rnd:NextNumber(40, 90)), -H / 2 + ((i - 1) % 6) * H / 5
			end
			local w, h = rnd:NextNumber(22, 40), rnd:NextNumber(30, 95)
			local c = ({ MAU.kem, MAU.xam, MAU.be, MAU.xanh_nhat, MAU.hong, MAU.trang })[rnd:NextInteger(1, 6)]
			local cf = G * CFrame.new(x, NEN_Y, z)
			khoi(xa, "NhaXa", Vector3.new(w, h, 22), cf * CFrame.new(0, h / 2, 0), c, Enum.Material.Concrete)
			for t = 1, math.floor(h / 10) do
				khoi(xa, "KinhNhaXa", Vector3.new(w - 3, 2.6, 0.3), cf * CFrame.new(0, t * 10 - 4, 11.1), Color3.fromRGB(110, 150, 185), Enum.Material.Glass)
			end
		end
	elseif kieu == "doi" then
		for i = 1, 7 do
			local r = rnd:NextNumber(110, 220)
			cau(xa, "Doi", r, (G * CFrame.new(-W + (i - 1) * W / 3, NEN_Y - r * 0.3, -H / 2 - 60 - r * 0.4)).Position,
				MAU.xanh_la:Lerp(MAU.xanh_la_dam, rnd:NextNumber(0.2, 0.7)), Enum.Material.Grass)
		end
	elseif kieu == "bien" then
		local nuoc = khoi(xa, "Bien", Vector3.new(1000, 1, 420), G * CFrame.new(0, NEN_Y - 0.6, -H / 2 - 230), Color3.fromRGB(60, 140, 200), Enum.Material.Glass)
		nuoc.Transparency = 0.1
		khoi(xa, "BaiCat", Vector3.new(1000, 1, 22), G * CFrame.new(0, NEN_Y - 0.55, -H / 2 - 10), NEN.cat[2], Enum.Material.Sand)
	end
	if kieu == "cay" or kieu == "doi" or kieu == "pho" then
		local so = if kieu == "pho" then 10 else 34
		for i = 1, so do
			local x, z
			if i % 3 == 0 then
				x, z = (if i % 2 == 0 then -1 else 1) * (W / 2 + rnd:NextNumber(6, 30)), rnd:NextNumber(-H / 2, H / 2)
			else
				x, z = rnd:NextNumber(-W / 2 - 30, W / 2 + 30), -H / 2 - rnd:NextNumber(6, 40)
			end
			VAT.cay(xa, { o = { x, z }, cao = rnd:NextNumber(9, 15) })
		end
	end
end

---------------------------------------------------------------- nơi chốn, chỗ đứng, đồ vật
local function doCao(x: number, z: number): number
	local tham = RaycastParams.new()
	tham.FilterType = Enum.RaycastFilterType.Include
	tham.FilterDescendantsInstances = san
	local goc = (G * CFrame.new(x, 80, z)).Position
	local kq = workspace:Raycast(goc, Vector3.new(0, -120, 0), tham)
	return if kq then kq.Position.Y else NEN_Y
end

local function moc(cha: Instance, ten: string, x: number, z: number, huong: Vector3?): Part
	local y = doCao(x, z)
	local p = Vector3.new((G * CFrame.new(x, 0, z)).Position.X, y, (G * CFrame.new(x, 0, z)).Position.Z)
	local m = khoi(cha, ten, Vector3.new(2, 0.2, 2), CFrame.lookAt(p, p + (huong or Vector3.new(0, 0, 1))), MAU.vang)
	m.Transparency, m.CanCollide, m.CanQuery, m.CanTouch = 1, false, false, false
	m:SetAttribute("TenViet", ten)
	return m
end

---------------------------------------------------------------- dựng 1 bối cảnh
local function khongDauDon(s: string): string
	return string.lower(s)
end

-- CHỐNG LOANG MÀU (z-fighting): hai mảng phẳng khác màu có MẶT TRÊN TRÙNG ĐỘ CAO và chồng lên nhau
-- (vd nền sân 120x88 và mảng màu 48x76 cùng đỉnh 1.3) -> card đồ hoạ không biết mặt nào ở trên, màu
-- nhấp nháy loang lổ răng cưa theo từng khung hình. Sửa: mảng nhỏ hơn được nâng lên cao hơn mảng bên
-- dưới 0.02 stud (mắt không thấy, nhưng luôn vẽ đúng thứ tự). Chạy lại nhiều lần không đổi thêm.
local NANG = 0.02
function M.chongNhapNhay(goc: Instance): number
	local ds = {}
	for _, p in goc:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 0.95 and not p:IsA("Terrain") then
			local cf, s = p.CFrame, p.Size
			-- phẳng, nằm ngang (chỉ xoay quanh trục đứng)
			if math.abs(cf.UpVector.Y) > 0.999 and s.Y <= 3 and math.min(s.X, s.Z) >= 0.5 then
				local rx = math.abs(cf.RightVector.X) * s.X + math.abs(cf.LookVector.X) * s.Z
				local rz = math.abs(cf.RightVector.Z) * s.X + math.abs(cf.LookVector.Z) * s.Z
				table.insert(ds, {
					p = p, dt = s.X * s.Z,
					x0 = cf.Position.X - rx / 2, x1 = cf.Position.X + rx / 2,
					z0 = cf.Position.Z - rz / 2, z1 = cf.Position.Z + rz / 2,
				})
			end
		end
	end
	-- mảng to (nền) giữ nguyên; mảng nhỏ hơn đặt lên trên
	table.sort(ds, function(a, b)
		return a.dt > b.dt
	end)
	local soSua = 0
	for i, a in ds do
		local top0 = a.p.Position.Y + a.p.Size.Y / 2
		local top = top0
		-- nâng dần cho tới khi KHÔNG còn trùng mặt với mảng nào đã xếp bên dưới (nâng qua B có thể lại trùng A)
		for _ = 1, 20 do
			local can = -math.huge
			for j = 1, i - 1 do
				local b = ds[j]
				if a.x0 < b.x1 - 0.01 and b.x0 < a.x1 - 0.01 and a.z0 < b.z1 - 0.01 and b.z0 < a.z1 - 0.01
					and (a.p.Color ~= b.p.Color or a.p.Material ~= b.p.Material) then
					local tb = b.p.Position.Y + b.p.Size.Y / 2
					-- chỉ xét mặt trên gần trùng (lệch < 0.015): lệch nhiều hơn là vật thật cao hơn, không nhấp nháy
					if math.abs(top - tb) < NANG * 0.75 then
						can = math.max(can, tb)
					end
				end
			end
			if can == -math.huge then
				break
			end
			top = can + NANG
		end
		local d = top - top0
		if d > 0.001 then
			a.p.Position += Vector3.new(0, d, 0)
			a.p:SetAttribute("ChongNhapNhay", (a.p:GetAttribute("ChongNhapNhay") or 0) + d)
			soSua += 1
		end
	end
	return soSua
end

-- khung chữ nhật (tâm, nửa bề rộng) một bối cảnh đang chiếm trên mặt đất, tính theo sân + các mốc
local function vungChiem(c: Instance): (Vector3?, number)
	local s = c:FindFirstChild("San")
	if c:GetAttribute("TuDong") and s and s:IsA("BasePart") then
		return s.Position, 1024 -- nền đất xa của bối cảnh tự dựng rộng 2048
	end
	if c:IsA("Model") then
		local cf, co = c:GetBoundingBox()
		return cf.Position, math.max(co.X, co.Z) / 2
	end
	return nil, 0
end
-- có bối cảnh KHÁC nằm chồng lên chỗ (x, nửa rộng r) không? (map cũ đã xoá khỏi kho vẫn còn trong Studio,
-- map mới lấy lại đúng số chỗ đó -> hai map lồng vào nhau, nhìn ra toàn map cũ)
local function biChong(goc: Instance?, x: number, r: number): boolean
	for _, c in workspace:GetChildren() do
		if c ~= goc and c:GetAttribute("BoiCanh") then
			local o, rc = vungChiem(c)
			if o and math.abs(o.X - x) < r + rc then
				return true
			end
		end
	end
	return false
end
local function choTrongX(goc: Instance?, x0: number, r: number): number
	if not biChong(goc, x0, r) then
		return x0
	end
	for i = 1, 80 do
		local x = GOC_X + i * CACH
		if not biChong(goc, x, r) then
			return x
		end
	end
	return x0
end
local function goChong(c: Instance)
	local o, r = vungChiem(c)
	if o and c:IsA("Model") then
		local x = choTrongX(c, o.X, r)
		if x ~= o.X then
			c:PivotTo(CFrame.new(x - o.X, 0, 0) * c:GetPivot())
		end
	end
end

-- map dựng tay (phòng học, sân chơi): place chưa có thì đặt bản kèm theo tool vào
local function datCoSan(bv)
	for _, c in workspace:GetChildren() do
		local t = c:GetAttribute("BoiCanh")
		if t and khongDauDon(t) == khongDauDon(bv.ten) then
			return "co", c
		end
	end
	if type(bv.du_lieu) ~= "string" then
		error("place này chưa có map và tool không có bản kèm theo")
	end
	local du = game:GetService("EncodingService"):Base64Decode(buffer.fromstring(bv.du_lieu))
	local ds = game:GetService("SerializationService"):DeserializeInstancesAsync(du)
	local goc = ds[1]
	if not goc or not goc:GetAttribute("BoiCanh") then
		error("tệp map kèm theo bị hỏng")
	end
	goc.Parent = workspace
	goChong(goc)
	return "moi", goc
end

-- đưa khung nhìn Studio tới map: đứng phía trước (+Z), nhìn vào vùng nhân vật diễn
function M.nhin(c: Instance)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, ten in { "Moc", "XuatPhat" } do
		local f = c:FindFirstChild(ten)
		for _, p in (if f then f:GetDescendants() else {}) do
			if p:IsA("BasePart") then
				lo, hi = lo:Min(p.Position), hi:Max(p.Position)
			end
		end
	end
	if lo.X > hi.X then
		return
	end
	local giua, cam = (lo + hi) / 2, workspace.CurrentCamera
	local tu: Vector3
	if c:GetAttribute("TrongNha") then -- trong nhà: máy phải ở dưới trần, trong tường
		tu = Vector3.new(hi.X, lo.Y + 9, hi.Z)
		giua = Vector3.new(lo.X, lo.Y + 3, lo.Z)
	else
		local r = math.clamp(math.max(hi.X - lo.X, hi.Z - lo.Z, hi.Y - lo.Y), 60, 170)
		tu = giua + Vector3.new(0, r * 0.45, r * 0.95)
	end
	cam.CFrame = CFrame.lookAt(tu, giua)
	cam.Focus = CFrame.new(giua)
end

function M.dungMot(bv, tenNV: { string })
	if bv.co_san then
		return datCoSan(bv)
	end
	-- bối cảnh cũ cùng tên: dựng tay thì giữ nguyên, tự dựng mà bản vẽ đổi thì dựng lại
	for _, c in workspace:GetChildren() do
		local t = c:GetAttribute("BoiCanh")
		if t and khongDauDon(t) == khongDauDon(bv.ten) then
			if not c:GetAttribute("TuDong") then
				pcall(M.chongNhapNhay, c)
				return "giu", c
			end
			if c:GetAttribute("Bam") == bv.bam .. "/" .. PHIEN_BAN then
				goChong(c)
				pcall(M.chongNhapNhay, c)
				return "co", c
			end
			c:Destroy()
		end
	end
	san = {}
	local seed = 0
	for i = 1, #bv.ten do
		seed = (seed * 31 + string.byte(bv.ten, i)) % 2147483647
	end
	rnd = Random.new(seed)
	G = CFrame.new(choTrongX(nil, GOC_X + (bv.vi_tri or 1) * CACH, 1024), 0, 0)
	canh = Instance.new("Model")
	canh.Name = "BoiCanh_" .. bv.ten
	canh:SetAttribute("BoiCanh", bv.ten)
	canh:SetAttribute("TuDong", true)
	canh:SetAttribute("Bam", bv.bam .. "/" .. PHIEN_BAN)
	canh:SetAttribute("TrongNha", bv.trong_nha == true)
	canh.Parent = workspace
	nen(bv)
	local vat = Instance.new("Folder")
	vat.Name = "Vat"
	vat.Parent = canh
	local loi = {}
	for _, v in bv.vat or {} do
		local f = VAT[v.loai] or VAT.hop
		local ok, e = pcall(f, vat, v)
		if not ok then
			table.insert(loi, tostring(v.loai) .. ": " .. tostring(e))
		end
	end
	local thuMucMoc = Instance.new("Folder")
	thuMucMoc.Name = "Moc"
	thuMucMoc.Parent = canh
	for _, n in bv.noi_chon or {} do
		local m = moc(thuMucMoc, n.ten, n.o[1], n.o[2])
		-- hướng xếp hàng khi nhiều người cùng đứng đây (DaoDien đọc HuongXep)
		if type(n.xep) == "table" and #n.xep >= 2 then
			m:SetAttribute("HuongXep", Vector3.new(n.xep[1], 0, n.xep[2]))
		end
	end
	-- chỗ đứng đầu cảnh: xếp hàng ngang quanh điểm xuất phát, quay mặt ra camera
	local xp = Instance.new("Folder")
	xp.Name = "XuatPhat"
	xp.Parent = canh
	local o = bv.xuat_phat or { 0, 0 }
	local n = #tenNV
	for i, ten in tenNV do
		local hang = math.floor((i - 1) / 6)
		local trongHang = math.min(6, n - hang * 6)
		local x = o[1] + ((i - 1) % 6 - (trongHang - 1) / 2) * 4.4
		local z = o[2] - hang * 4.5
		moc(xp, ten, x, z).Transparency = 1
	end
	local dv = Instance.new("Folder")
	dv.Name = "DoVat"
	dv.Parent = canh
	for _, d in bv.do_vat or {} do
		local m = Instance.new("Model")
		m.Name = d.ten
		m:SetAttribute("TenViet", d.ten)
		m:SetAttribute("ChuBay", d.chu_bay)
		local y = doCao(d.o[1], d.o[2])
		local p = cau(m, "Vat", 1.4, Vector3.new((G * CFrame.new(d.o[1], 0, d.o[2])).Position.X, y + 0.7, (G * CFrame.new(d.o[1], 0, d.o[2])).Position.Z),
			mau(d.mau, MAU.vang), Enum.Material.Neon)
		m.PrimaryPart = p
		m.Parent = dv
	end
	pcall(M.chongNhapNhay, canh)
	return "moi", canh, loi
end

-- 2026-12-28: mạng Roblox quá giờ lúc dựng nhân vật -> Roblox lặng lẽ thay bằng thân khối mặc định (mặt dán lệch) hoặc
-- thiếu tóc / mũ, plugin lại coi là dựng xong nên không bao giờ dựng lại. Thấy vậy thì xoá dấu đã dựng rồi báo lỗi để nạp lại.
local THAN_THAY = { UpperTorso = "7430071038", LowerTorso = "7430071109", LeftUpperArm = "7430071044", RightUpperArm = "7430071041",
	LeftUpperLeg = "7430071065", RightUpperLeg = "7430071119", Head = "123480233606534" }
local THUOC = { UpperTorso = "Torso", LowerTorso = "Torso", LeftUpperArm = "LeftArm", RightUpperArm = "RightArm",
	LeftUpperLeg = "LeftLeg", RightUpperLeg = "RightLeg", Head = "Head" }
local function dungThieu(m: Instance): (boolean, boolean)
	local ok, cfg = pcall(function()
		return game:GetService("HttpService"):JSONDecode(m:GetAttribute("CfgHash"))
	end)
	local nh = ok and type(cfg) == "table" and cfg[1]
	local body = type(nh) == "table" and nh.body
	local thanSai = false
	if type(body) == "table" then
		for ten, ma in THAN_THAY do
			local p = m:FindFirstChild(ten)
			if (tonumber(body[THUOC[ten]]) or 0) ~= 0 and p and p:IsA("MeshPart") and string.find(p.MeshId, ma, 1, true) then
				thanSai = true
			end
		end
	end
	local thieuDo = false
	pcall(function()
		local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
		local moTa = hum:FindFirstChildOfClass("HumanoidDescription") :: HumanoidDescription
		local co = 0
		for _, c in m:GetChildren() do
			if c:IsA("Accessory") then
				co += 1
			end
		end
		thieuDo = co < #moTa:GetAccessories(true)
	end)
	return thanSai, thieuDo
end
local function kiemDienVien(bao: { string })
	local dv = workspace:FindFirstChild("DienVien")
	local lai = {}
	for _, m in dv and dv:GetChildren() or {} do
		if m:IsA("Model") and m:GetAttribute("CfgHash") then
			local thanSai, thieuDo = dungThieu(m)
			local lan = m:GetAttribute("DungThieu") or 0
			if not (thanSai or thieuDo) then
				m:SetAttribute("DungThieu", nil)
			elseif lan < 1 then
				m:SetAttribute("DungThieu", lan + 1)
				m:SetAttribute("CfgHash", "")
				table.insert(lai, m.Name)
			elseif thanSai then
				m:SetAttribute("DungThieu", nil) -- lần nạp sau thử tiếp
				m:SetAttribute("CfgHash", "")
				table.insert(bao, "Roblox chưa tải được thân hình của " .. m.Name .. ", lần nạp sau sẽ dựng lại")
			end
		end
	end
	if #lai > 0 then
		error("Roblox tải thiếu hình của " .. table.concat(lai, ", ") .. " (mạng chậm), đang dựng lại", 0)
	end
end

-- dựng mọi bối cảnh trong danh sách; trả về số dựng mới + danh sách thông báo
function M.dung(ds, tenNV: { string })
	local soMoi, bao = 0, {}
	local nhin: Instance?
	for _, bv in ds or {} do
		local ok, kq, c, loi = pcall(M.dungMot, bv, tenNV)
		if ok and bv.nhin then
			nhin = c
		end
		if not ok then
			table.insert(bao, "Lỗi dựng bối cảnh " .. tostring(bv.ten) .. ": " .. tostring(kq))
		elseif kq == "moi" then
			soMoi += 1
			table.insert(bao, "Đã dựng bối cảnh mới: " .. bv.ten)
			for _, l in loi or {} do
				table.insert(bao, "  (bỏ qua 1 vật " .. l .. ")")
			end
		end
	end
	kiemDienVien(bao)
	-- 2026-12-28: place bật StreamingEnabled (mặc định của place mới) -> map của phim phải luôn được tải đủ lúc Play,
	-- map tự dựng không dùng trong phim này trả về mặc định cho nhẹ máy
	local dung: { [string]: boolean } = {}
	for _, bv in ds or {} do
		dung[khongDauDon(bv.ten)] = true
	end
	for _, c in workspace:GetChildren() do
		local t = c:GetAttribute("BoiCanh")
		if t and c:IsA("Model") then
			if dung[khongDauDon(t)] then
				c.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			elseif c:GetAttribute("TuDong") then
				c.ModelStreamingMode = Enum.ModelStreamingMode.Default
			end
		end
	end
	-- diễn viên cũng vậy: đưa sang map xa là bị gỡ rồi tải lại bản trần (mất quần áo, bộ 3D, quay về chỗ cũ)
	local dv = workspace:FindFirstChild("DienVien")
	for _, n in dv and dv:GetChildren() or {} do
		if n:IsA("Model") then
			n.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end
	end
	-- 2026-12-27: nạp xong thì Studio phải hiện đúng map của phim (trước đây khung nhìn vẫn đứng ở map cũ)
	if nhin and pcall(M.nhin, nhin) then
		table.insert(bao, "Đang hiện map: " .. tostring(nhin:GetAttribute("BoiCanh")))
	end
	return soMoi, bao
end

return M
