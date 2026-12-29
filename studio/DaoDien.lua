-- DaoDien: đọc kịch bản tiếng Việt và điều khiển nhân vật + camera (chạy trên máy người xem)

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Goc = script.Parent
local KhuonMat = require(Goc:WaitForChild("KhuonMat"))
-- HanhDong: tìm đường tránh vật cản + thư viện hành động mới (tool ghi khi Nạp phim)
local HanhDong: any
do
	local ok, m = pcall(function()
		return require(Goc:WaitForChild("HanhDong", 5) :: ModuleScript)
	end)
	if ok and type(m) == "table" then
		HanhDong = m
	else
		warn("[PHIM] Không nạp được HanhDong: " .. tostring(m))
		HanhDong = { khoiTao = function() end, datLai = function() end, lam = function() return false end,
			matDat = function() return 0 end }
	end
end
-- DienAnh: đạo diễn hình ảnh (tự cắt cảnh nhanh, nhiều góc máy, hiệu ứng 2D, màu rực) - tool ghi khi Nạp phim
local DienAnh: any = {}
do
	local ms = Goc:WaitForChild("DienAnh", 5)
	if ms then
		local ok, m = pcall(require, ms)
		if ok and type(m) == "table" then
			DienAnh = m
		else
			warn("[PHIM] Không nạp được DienAnh: " .. tostring(m))
		end
	end
end
local DaoCu = Goc:WaitForChild("DaoCu")

local D = {}

local camera = workspace.CurrentCamera
local phim = workspace:WaitForChild("PhimTruong")
local moc = phim:WaitForChild("Moc")
local tuong = phim:WaitForChild("Tuong")
local MAT_TUONG_Z = tuong.Position.Z + tuong.Size.Z / 2
local DINH_Y = tuong.Position.Y + tuong.Size.Y / 2
local DAT_Y = 0
local Lighting = game:GetService("Lighting")

-- bối cảnh đang quay (mặc định: sân vách đá PhimTruong)
local boiCanh: Instance = phim
local canhCaiDat: { [string]: { gio: string?, troi: string? } } = {}
local quatQuay: { Model } = {}

local ANIM_ID = {
	idle = 507766388, walk = 913402848, run = 913376220, climb = 507765644, fall = 507767968,
	jump = 507765000, wave = 507770239, point = 507770453, cheer = 507770677, laugh = 507770818,
	dance = 507771019, slash = 522635514,
	-- tư thế tạo bằng AI (giống video)
	nhunvai = 87582245776888, khoanhtay = 138590845120498, giudam = 106351831478212,
	ronren = 128495052946135, omat = 110663020671661, chongnanh = 90980154913251,
	ammung = 118360503575917, runso = 134787036210094, chegieu = 80292791315482,
	gaidau = 86167997626838, tat2 = 96166491691951,
}
local LAP = { idle = true, walk = true, run = true, climb = true, fall = true, dance = true,
	khoanhtay = true, chongnanh = true, ronren = true, runso = true, omat = true }

---------------------------------------------------------------- chữ không dấu
local BANG = {}
do
	local nhom = {
		a = "àáạảãâầấậẩẫăằắặẳẵÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴ",
		e = "èéẹẻẽêềếệểễÈÉẸẺẼÊỀẾỆỂỄ",
		i = "ìíịỉĩÌÍỊỈĨ",
		o = "òóọỏõôồốộổỗơờớợởỡÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠ",
		u = "ùúụủũưừứựửữÙÚỤỦŨƯỪỨỰỬỮ",
		y = "ỳýỵỷỹỲÝỴỶỸ",
		d = "đĐ",
	}
	for chu, chuoi in nhom do
		for _, cp in utf8.codes(chuoi) do
			BANG[cp] = chu
		end
	end
end

local function trim(s: string): string
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function khongDau(s: string): string
	local ok, kq = pcall(function()
		local out = {}
		for _, cp in utf8.codes(s) do
			if cp >= 0x300 and cp <= 0x36F then
				continue -- dấu tổ hợp
			end
			out[#out + 1] = BANG[cp] or utf8.char(cp)
		end
		return table.concat(out)
	end)
	local r = string.lower(if ok then kq else s)
	r = r:gsub("%s+", " ")
	return trim(r)
end

local CAM_XUC = {
	["binh thuong"] = "binhthuong", vui = "vui", ["vui ve"] = "vui", cuoi = "cuoi", ["cuoi lon"] = "cuoi",
	buon = "buon", khoc = "khoc", ["tuc gian"] = "tucgian", gian = "tucgian", ["gian du"] = "tucgian",
	so = "sohai", ["so hai"] = "sohai", ["ngac nhien"] = "ngacnhien", ["bat ngo"] = "ngacnhien",
	tim = "tim", yeu = "tim", ["nham hiem"] = "nhamhiem", ["gian xao"] = "nhamhiem", deu = "nhamhiem",
}
local function camXuc(s: string?): string?
	if not s then
		return nil
	end
	local k = khongDau(s)
	-- 10 cảm xúc gốc, rồi tới kho biểu cảm anime (vd "cười toe toét" -> "cuoitoe")
	return CAM_XUC[k] or (KhuonMat.tim and KhuonMat.tim(k)) or nil
end

---------------------------------------------------------------- diễn viên
type DienVien = {
	model: Model, ten: string, root: BasePart, head: BasePart, animator: Animator,
	tracks: { [string]: AnimationTrack }, base: string?, caoGoc: number, lanX: number,
	mauTen: Color3, trangThai: string, coMat: boolean?,
}
local dienVien: { [string]: DienVien } = {}
local danhSach: { DienVien } = {}

local function napDienVien()
	for _, m in workspace:WaitForChild("DienVien"):GetChildren() do
		if m:IsA("Model") and m:FindFirstChild("Humanoid") then
			local hum = m:FindFirstChild("Humanoid") :: Humanoid
			local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
			local a: DienVien = {
				model = m, ten = m.Name, root = m:WaitForChild("HumanoidRootPart") :: BasePart,
				head = m:WaitForChild("Head") :: BasePart, animator = animator, tracks = {}, base = nil,
				caoGoc = m:GetAttribute("CaoGoc") or 3, lanX = m:GetAttribute("LanX") or 0,
				mauTen = m:GetAttribute("MauTen") or Color3.new(1, 1, 1), trangThai = "dung",
			}
			if a.root.Position.Y > DINH_Y then
				a.trangThai = "tren"
			end
			dienVien[khongDau(m.Name)] = a
			table.insert(danhSach, a)
		end
	end
end

local function track(a: DienVien, ten: string): AnimationTrack
	local t = a.tracks[ten]
	if not t then
		local an = Instance.new("Animation")
		an.AnimationId = "rbxassetid://" .. ANIM_ID[ten]
		t = a.animator:LoadAnimation(an)
		t.Looped = LAP[ten] == true
		t.Priority = if ten == "idle" then Enum.AnimationPriority.Idle
			elseif LAP[ten] then Enum.AnimationPriority.Movement
			else Enum.AnimationPriority.Action
		a.tracks[ten] = t
	end
	return t
end

local function nen(a: DienVien, ten: string?, toc: number?)
	if a.base == ten then
		if ten then
			track(a, ten):AdjustSpeed(toc or 1)
		end
		return
	end
	if a.base then
		track(a, a.base):Stop(0.2)
	end
	a.base = ten
	if ten then
		track(a, ten):Play(0.2, 1, toc or 1)
	end
end

local function dien(a: DienVien, ten: string, toc: number?, cho: boolean?)
	local t = track(a, ten)
	t:Play(0.1, 1, toc or 1)
	if cho then
		local bd = os.clock()
		while t.Length == 0 and os.clock() - bd < 1 do
			task.wait()
		end
		task.wait(math.min(t.Length / (toc or 1), 3.5))
	end
	return t
end

---------------------------------------------------------------- tiện ích
local function tween(obj: Instance, props: any, t: number, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(obj, TweenInfo.new(math.max(t, 0.01), style or Enum.EasingStyle.Linear, dir or Enum.EasingDirection.InOut), props)
	tw:Play()
	return tw
end
local function doi(tw: Tween)
	if tw.PlaybackState ~= Enum.PlaybackState.Completed then
		tw.Completed:Wait()
	end
end

local function phang(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function chanCua(b: DienVien): Vector3
	local p = b.root.Position
	if b.trangThai == "nam" then
		return Vector3.new(p.X, HanhDong.matDat(p), p.Z)
	end
	return Vector3.new(p.X, p.Y - b.caoGoc + ((b :: any).haXe or 0), p.Z)
end

-- trả về: điểm dưới chân, diễn viên (nếu đích là một người)
-- mặt đất thật tại một điểm (cỏ địa hình, sàn, bậc...): dò từ trên cao xuống, kể cả khi mốc nằm lút dưới đất
local function datTai(p: Vector3): number
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	-- bỏ diễn viên + đồ vật cầm được: không bao giờ "đứng trên" vương miện, quả trứng đặt ở mốc
	rp.FilterDescendantsInstances = if HanhDong.khongPhaiNen then HanhDong.khongPhaiNen()
		else { workspace:FindFirstChild("DienVien") :: Instance }
	rp.RespectCanCollide = true
	local kq = workspace:Raycast(p + Vector3.new(0, 5, 0), Vector3.new(0, -12, 0), rp)
	if kq and kq.Position.Y > p.Y - 3 and kq.Position.Y < p.Y + 4.5 then
		return kq.Position.Y
	end
	return p.Y
end
local mocVuaTim: BasePart? = nil
local function timDiem(a: DienVien, ten: string): (Vector3?, DienVien?)
	local k = khongDau(ten)
	mocVuaTim = nil
	if dienVien[k] then
		return chanCua(dienVien[k]), dienVien[k]
	end
	if k == "tuong" or k == "chan tuong" or k == "buc tuong" then
		local q = Vector3.new(a.lanX, DAT_Y, MAT_TUONG_Z + 3)
		return Vector3.new(q.X, datTai(q), q.Z), nil
	end
	-- chỉ tìm trong map đang quay: trước đây map không có nơi đó thì lấy mốc trùng tên của map vách đá
	-- ("giữa sân", "sân khấu") -> nhân vật chạy về map cũ
	local mocCanh = boiCanh:FindFirstChild("Moc")
	for _, thuMuc in { mocCanh or (if boiCanh == phim then moc else nil) } do
		for _, m in thuMuc:GetChildren() do
			if m:IsA("BasePart") and (khongDau(m.Name) == k or khongDau(m:GetAttribute("TenViet") or "") == k) then
				mocVuaTim = m
				return Vector3.new(m.Position.X, datTai(m.Position), m.Position.Z), nil
			end
		end
	end
	warn("[PHIM] Không tìm thấy địa điểm/nhân vật: " .. ten)
	return nil, nil
end

---------------------------------------------------------------- hiệu ứng
local rungDen, rungManh = 0, 0
local function rungCamera(tg: number, manh: number)
	rungDen = os.clock() + tg
	rungManh = manh
end

local function chuBay(pos: Vector3, chu: string, mau: Color3, co: number?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = pos
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(co or 230, (co or 230) * 0.42)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = chu
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = mau
	t.Rotation = math.random(-12, 12)
	local s = Instance.new("UIStroke")
	s.Thickness = 4
	s.Color = Color3.new(0, 0, 0)
	s.Parent = t
	t.Parent = bb
	bb.Parent = p
	p.Parent = workspace
	tween(p, { Position = pos + Vector3.new(0, 3, 0) }, 1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(0.7, function()
		tween(t, { TextTransparency = 1 }, 0.4)
		tween(s, { Transparency = 1 }, 0.4)
	end)
	task.delay(1.3, function()
		p:Destroy()
	end)
end

local function khoi(pos: Vector3)
	for i = 1, 10 do
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.new(1, 1, 1)
		p.Size = Vector3.one * 1.5
		p.Position = pos + Vector3.new(math.random(-15, 15) / 10, math.random(0, 40) / 10, math.random(-15, 15) / 10)
		p.Parent = workspace
		tween(p, { Size = Vector3.one * 4, Transparency = 1, Position = p.Position + Vector3.new(0, 1.5, 0) }, 0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.75, function()
			p:Destroy()
		end)
	end
end

---------------------------------------------------------------- camera
type CheDo = { kieu: string, a: DienVien? }
local camCoSo: CheDo = { kieu = "toan" }
local camTam: CheDo? = nil
local camKhoa = false
-- "Camera: góc riêng ..." (người dùng tự xoay máy trong tool): giữ đúng góc đó tới shot sau, đạo diễn không tự cắt
local camRieng = false
local snap = true
local camGoc: CFrame = camera.CFrame

-- trong nhà: kéo camera ra trước tường/vật cản để không bị che
local thamSoTia = RaycastParams.new()
thamSoTia.FilterType = Enum.RaycastFilterType.Exclude
local mayMua: Part? = nil
local thamSoCan = RaycastParams.new()
thamSoCan.FilterType = Enum.RaycastFilterType.Exclude
local function khoangTrong(tam: Vector3, dich: Vector3, ts: RaycastParams?): number
	local tu = dich - tam
	local kq
	if ts then
		-- dò bằng khối cầu: người đứng lệch sang một chút cũng tính là che
		kq = workspace:Spherecast(tam + tu.Unit * 1.3, 1.25, tu - tu.Unit * 1.3, ts)
	else
		kq = workspace:Raycast(tam, tu, thamSoTia)
	end
	if kq then
		return (kq.Position - tam).Magnitude - 0.6
	end
	return tu.Magnitude
end
local function neVatCan(cf: CFrame, tam: Vector3): CFrame
	if not boiCanh:GetAttribute("TrongNha") then
		return cf
	end
	local tu = cf.Position - tam
	local d = khoangTrong(tam, cf.Position)
	if d >= tu.Magnitude then
		return cf
	end
	local pos = tam + tu.Unit * math.max(d, 1)
	return CFrame.lookAt(pos, pos + cf.LookVector)
end

local loiMayLuc = 0
local function tinhCam(m: CheDo): CFrame
	if m.kieu == "rieng" then
		-- góc riêng: máy đặt theo hệ toạ độ của nhân vật (xoay theo hướng mặt nhân vật, đi theo người)
		-- xoay 0 = trước mặt, dương = vòng sang trái nhân vật; dốc dương = máy cao nhìn xuống; tâm = điểm nhìn so với HumanoidRootPart
		local r = m :: any
		if r.a then
			local a = r.a
			local lv = phang(a.root.CFrame.LookVector)
			local yaw = if lv.Magnitude > 0.01 then CFrame.lookAt(Vector3.zero, lv.Unit) else CFrame.new()
			local goc = CFrame.new(a.root.Position) * yaw
			local x, d = math.rad(r.xoay), math.rad(r.doc)
			local huong = Vector3.new(-math.sin(x) * math.cos(d), math.sin(d), -math.cos(x) * math.cos(d))
			return CFrame.lookAt(goc * (r.tam + huong * r.xa), goc * r.tam)
		end
		return CFrame.lookAt(r.dat, r.nhin)
	end
	if m.kieu == "da" and DienAnh.tinhCam then
		local ok, cf = pcall(DienAnh.tinhCam, m)
		if ok and cf then
			return cf
		end
		if not ok and os.clock() > loiMayLuc then
			loiMayLuc = os.clock() + 2
			warn("[LOI MAY QUAY] " .. tostring(cf))
		end
	end
	if m.kieu == "can" and m.a then
		local a = m.a
		local h = a.head.Position
		local huong: Vector3
		if a.trangThai == "leo" then
			-- đang bám tường: quay chéo từ bên cạnh để thấy nửa mặt
			local ben = if a.root.Position.X >= 0 then 1 else -1
			return CFrame.lookAt(h + Vector3.new(ben * 5.5, 1.2, 5), h)
		elseif a.trangThai == "nam" then
			return CFrame.lookAt(h + Vector3.new(1.5, 6, 3), h)
		else
			local lv = phang(a.root.CFrame.LookVector)
			huong = if lv.Magnitude > 0.01 then lv.Unit else Vector3.new(0, 0, 1)
			huong = (CFrame.Angles(0, math.rad(18), 0) * huong + Vector3.new(0, 0.12, 0)).Unit
		end
		-- trong nhà: nếu sau lưng camera là tường thì xoay sang góc khác còn trống
		-- (vật cản gồm cả nhân vật khác, trừ người đang được quay)
		thamSoCan.FilterDescendantsInstances = { a.model, mayMua :: any }
		if boiCanh:GetAttribute("TrongNha") then
			local d0 = khoangTrong(h, h + huong * 7.5, thamSoCan)
			if d0 < 7.4 then
				-- thử các góc xoay quanh người nói; không được thì nâng camera cao lên qua đầu người chắn
				-- ưu tiên: góc trước mặt -> nâng cao trước mặt -> mới tới góc sau lưng
				local tot, xa = huong, d0
				local thuTu = {}
				for _, nang in { 0, 0.55 } do
					for _, goc in { 0, 30, -30, 60, -60, 90, -90 } do
						table.insert(thuTu, { goc, nang })
					end
				end
				for _, goc in { 125, -125, 160, -160 } do
					table.insert(thuTu, { goc, 0.3 })
				end
				for _, t in thuTu do
					local hg = (CFrame.Angles(0, math.rad(t[1]), 0) * huong + Vector3.new(0, t[2], 0)).Unit
					local d = khoangTrong(h, h + hg * 7.5, thamSoCan)
					if d > xa + 0.3 then
						tot, xa = hg, d
					end
					if d >= 7.4 then
						break
					end
				end
				huong = tot
			end
		end
		-- nhìn hơi cao hơn đầu một chút để bong bóng thoại nằm trọn trong khung
		return neVatCan(CFrame.lookAt(h + huong * 7.5, h + Vector3.new(0, 0.7, 0)), h)
	elseif m.kieu == "theo" and m.a then
		local p = m.a.root.Position
		return neVatCan(CFrame.lookAt(p + Vector3.new(9, 5, 17), p + Vector3.new(0, 1, 0)), p)
	elseif m.kieu == "tuong" then
		return CFrame.lookAt(Vector3.new(0, 26, MAT_TUONG_Z + 78), Vector3.new(0, 27, MAT_TUONG_Z))
	else
		-- toàn cảnh: bao trọn tất cả nhân vật
		local tong, so = Vector3.zero, 0
		for _, a in danhSach do
			if a.coMat then
				tong += a.root.Position
				so += 1
			end
		end
		local tam = tong / math.max(so, 1)
		local xa = 0
		for _, a in danhSach do
			if a.coMat then
				xa = math.max(xa, (a.root.Position - tam).Magnitude)
			end
		end
		local kc = math.max(24, xa * 1.7)
		return neVatCan(CFrame.lookAt(tam + Vector3.new(0.45, 0.35, 1).Unit * kc, tam + Vector3.new(0, 1, 0)), tam + Vector3.new(0, 1, 0))
	end
end

local function datCam(m: CheDo)
	camCoSo = m
	snap = true
end

local theoDau: { [Instance]: DienVien } = {}
local cheDoVat: { [Instance]: string } = {} -- "tay" khi đang quay cận tay (D4), còn lại "dau"
-- 2026-12-15: đồ đang cầm chỉ theo người trong phân cảnh đó; sang CUT / bối cảnh khác thì trả về chỗ cũ, bật lại đèn
local viTriGocVat: { [Instance]: CFrame } = {}
local function traDoVat()
	if HanhDong.donDaoCu then
		pcall(HanhDong.donDaoCu) -- quái, cổng, bảng... của phân cảnh trước
	end
	for vat in theoDau do
		local g = viTriGocVat[vat]
		if g then
			if vat:IsA("BasePart") then
				(vat :: BasePart).CFrame = g
			elseif vat:IsA("Model") then
				(vat :: Model):PivotTo(g)
			end
		end
		for _, l in vat:GetDescendants() do
			if l:IsA("Light") then
				(l :: Light).Enabled = true
			end
		end
	end
	table.clear(theoDau)
end

local function vongLapCamera(dt: number)
	camera.CameraType = Enum.CameraType.Scriptable
	local m = camTam or camCoSo
	camera.FieldOfView = if m.kieu == "da" and DienAnh.fov then DienAnh.fov(m) elseif m.kieu == "rieng" then (m :: any).ong else 60
	local dich = tinhCam(m)
	-- (không xét cờ camRieng: "Camera: tự động" tắt cờ nhưng khung hình vẫn giữ góc riêng tới cú máy kế tiếp)
	if m.kieu == "rieng" and (m :: any).a and DienAnh.mayRiengBiChan then
		local r = m :: any
		local chu = DienAnh.chuRieng(r, (dich * CFrame.new(0, 0, -r.xa)).Position)
		DienAnh.locRieng(dich, r)
		-- khung không có ai (góc đặt lệch khỏi chỗ nhân vật đang đứng) cũng coi như hỏng: quay thẳng người gần điểm ngắm nhất
		r.chan = if DienAnh.mayRiengBiChan(dich, chu) or not DienAnh.riengConDung(dich, r.ong, {}) then (r.chan or 0) + dt else 0
		if r.chan <= (if snap then 0 else 0.05) then
			local cu = r._tien
			dich, camera.FieldOfView = DienAnh.tienRieng(dich, r)
			if r._tien ~= cu then
				snap = true -- máy nhảy thẳng qua người lấn khung, không trôi xuyên qua họ
			end
		else
			-- có người bước vào che nhân vật: máy chuyển sang quay thẳng mặt nhân vật đang được quay
			print("[GOC RIENG] bi chan -> quay mat " .. tostring(chu.ten))
			camRieng = false
			DienAnh.quayMat(chu)
			m = camTam or camCoSo
			camera.FieldOfView = if m.kieu == "da" and DienAnh.fov then DienAnh.fov(m) else camera.FieldOfView
			dich = tinhCam(m)
		end
	end
	if m.kieu ~= "da" and m.kieu ~= "rieng" and DienAnh.khongAnAi then
		DienAnh.khongAnAi(m)
	end
	if snap or (m :: any).truc then
		camGoc = dich
		snap = false
	else
		camGoc = camGoc:Lerp(dich, math.clamp(dt * 5, 0, 1))
	end
	local cf = camGoc
	if os.clock() < rungDen then
		local r = rungManh * 0.03
		cf = cf * CFrame.Angles(math.random(-100, 100) / 100 * r, math.random(-100, 100) / 100 * r, 0)
	end
	-- 2026-12-22 chốt chặn cuối: máy KHÔNG BAO GIỜ nằm trong người (tóc, tay, thân), kể cả lúc máy đang lướt
	-- giữa 2 góc hoặc tay diễn viên vung tới: lùi máy ra sau (rồi tiến tới) từng 0.3 stud tới khi thoáng
	if DienAnh.mayMot and (DienAnh.mayMot(m) or (m.kieu == "rieng" and (m :: any)._chu)) then
		for _ = 1, 3 do
			if not DienAnh.trongNguoi(cf.Position, (m :: any)._chu or (m :: any).a) then
				break
			end
			cf = cf - cf.LookVector * 0.25
		end
	elseif DienAnh.trongNguoi and DienAnh.trongNguoi(cf.Position) then
		local xong = false
		for _, huong in { -1, 1 } do
			for i = 1, 12 do
				local thu = cf + cf.LookVector * (huong * 0.3 * i)
				if not DienAnh.trongNguoi(thu.Position) then
					cf = thu
					xong = true
					break
				end
			end
			if xong then
				break
			end
		end
	end
	camera.CFrame = cf
	-- đồ vật đang cầm: ĐỘI TRÊN ĐẦU như game trộm trứng (2026-12-22). Trước đây đặt giữa 2 bàn tay:
	-- tay buông xuống thì trứng (to gần bằng người) lọt vào tay + thân. Giờ đáy đồ vật luôn cao hơn
	-- điểm cao nhất của người cầm (cả mũ, tóc, tay giơ lên) -> không bao giờ xuyên người.
	for vat, a in theoDau do
		local laPart = vat:IsA("BasePart")
		local cfHop, co
		if laPart then
			cfHop, co = (vat :: BasePart).CFrame, (vat :: BasePart).Size
		else
			cfHop, co = (vat :: Model):GetBoundingBox()
		end
		local goc = if laPart then (vat :: BasePart).CFrame else (vat :: Model):GetPivot()
		local lechTam = goc:ToObjectSpace(cfHop) -- tâm hộp so với pivot (Model có pivot lệch tâm)
		-- D4 (2026-12-24): đang quay CẬN TAY người này và đồ nhỏ (<= 3,5 stud) -> đồ nằm ngay trước hai bàn tay suốt
		-- cảnh đó; hết cảnh lại đội lên đầu. Đổi chỗ đúng lúc máy cắt cảnh nên đặt thẳng, không bay ngang qua mặt.
		local tayQuay = DienAnh.tayDangQuay and DienAnh.tayDangQuay()
		local laTay = tayQuay == a and DienAnh.banTay ~= nil and math.max(co.X, co.Y, co.Z) <= 3.5
		local doiCho = cheDoVat[vat] == nil or (cheDoVat[vat] == "tay") ~= laTay -- vừa cầm lên: đặt thẳng vào chỗ, không bay ngang che mặt
		cheDoVat[vat] = if laTay then "tay" else "dau"
		if laTay then
			local lvT = phang(a.root.CFrame.LookVector)
			local fT = if lvT.Magnitude > 0.01 then lvT.Unit else Vector3.new(0, 0, 1)
			local yawT = CFrame.lookAt(Vector3.zero, fT)
			local tamT = DienAnh.banTay(a) + fT * (math.max(co.X, co.Z) * 0.5 + 0.15)
			local cfT = (CFrame.new(tamT) * yawT) * lechTam:Inverse()
			local cfDat = if doiCho then cfT else goc:Lerp(cfT, math.clamp(dt * 18, 0, 1))
			if laPart then
				(vat :: BasePart).CFrame = cfDat
			else
				(vat :: Model):PivotTo(cfDat)
			end
			continue
		end
		local cfN, szN = a.model:GetBoundingBox()
		local dinh = cfN.Position.Y + 0.5 * (math.abs(cfN.RightVector.Y) * szN.X + math.abs(cfN.UpVector.Y) * szN.Y + math.abs(cfN.LookVector.Y) * szN.Z)
		local caoVat = math.abs(cfHop.RightVector.Y) * co.X + math.abs(cfHop.UpVector.Y) * co.Y + math.abs(cfHop.LookVector.Y) * co.Z
		local lv = phang(a.root.CFrame.LookVector)
		local yaw = if lv.Magnitude > 0.01 then CFrame.lookAt(Vector3.zero, lv.Unit) else CFrame.new()
		local tamMoi = Vector3.new(a.head.Position.X, dinh + 0.25 + caoVat / 2, a.head.Position.Z)
		local cfMoi = (CFrame.new(tamMoi) * yaw) * lechTam:Inverse()
		local k = if doiCho then 1 else math.clamp(dt * 18, 0, 1)
		local cf = goc:Lerp(cfMoi, k)
		-- đang bay lên từ chỗ cũ: không bao giờ để lọt xuống dưới đỉnh đầu khi đã ở ngay trên người
		local tamSau = (cf * lechTam).Position
		if phang(tamSau - tamMoi).Magnitude < 2.5 and tamSau.Y < tamMoi.Y then
			cf = cf + Vector3.new(0, tamMoi.Y - tamSau.Y, 0)
		end
		if laPart then
			(vat :: BasePart).CFrame = cf
		else
			(vat :: Model):PivotTo(cf)
		end
	end
	if mayMua then
		mayMua.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 28, 0))
	end
	-- quạt trần, chong chóng... (Model có thuộc tính Quay = độ/giây)
	for _, q in quatQuay do
		q:PivotTo(q:GetPivot() * CFrame.Angles(0, math.rad(q:GetAttribute("Quay") or 0) * dt, 0))
	end
end

---------------------------------------------------------------- màn hình (tiêu đề, màn đen)
local manHinh: ScreenGui
local function taoManHinh()
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	manHinh = Instance.new("ScreenGui")
	manHinh.Name = "ManHinhPhim"
	manHinh.IgnoreGuiInset = true
	manHinh.ResetOnSpawn = false
	manHinh.DisplayOrder = 10
	local den = Instance.new("Frame")
	den.Name = "Den"
	den.Size = UDim2.fromScale(1, 1)
	den.BackgroundColor3 = Color3.new(0, 0, 0)
	den.BorderSizePixel = 0
	den.Parent = manHinh
	local td = Instance.new("TextLabel")
	td.Name = "TieuDe"
	td.AnchorPoint = Vector2.new(0.5, 0.5)
	td.Position = UDim2.fromScale(0.5, 0.77) -- phần dưới khung: không đè lên mặt nhân vật
	td.Size = UDim2.fromScale(0.85, 0.18)
	td.BackgroundTransparency = 1
	td.TextScaled = true
	td.Font = Enum.Font.FredokaOne
	td.TextColor3 = Color3.fromRGB(255, 215, 50)
	td.TextTransparency = 1
	td.Text = ""
	td.ZIndex = 5
	local s = Instance.new("UIStroke")
	s.Thickness = 6
	s.Transparency = 1
	s.Parent = td
	td.Parent = manHinh
	manHinh.Parent = pg
end

---------------------------------------------------------------- storyboard
-- tool bật Play chế độ storyboard: KHÔNG diễn, chỉ dàn cảnh (vị trí, hướng, biểu cảm, góc máy) từng shot rồi chụp cho người dùng duyệt
local SB = workspace:GetAttribute("PhimHuyen_Storyboard") == true
local sbCho = true -- shot hiện tại chưa chụp
local sbDaDien = false -- shot hiện tại đã có lệnh diễn (có gì để chụp)
local sbDongCuoi = 0 -- dòng kịch bản của lệnh diễn gần nhất
local sbSoAnh = 0
local function sbChup(dong: number)
	sbCho = false
	sbSoAnh += 1
	local sk = Goc:WaitForChild("SbSuKien", 10) :: RemoteEvent?
	-- 4 dấu tím ở 4 góc khung nhìn: tool dò dấu để cắt đúng khung phim trong cửa sổ Studio
	local sg = Instance.new("ScreenGui")
	sg.Name = "DauChup"
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 1000
	sg.ResetOnSpawn = false
	for _, p in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
		local d = Instance.new("Frame")
		d.BorderSizePixel = 0
		d.BackgroundColor3 = Color3.fromRGB(255, 0, 255)
		d.Size = UDim2.fromOffset(10, 10)
		d.AnchorPoint = Vector2.new(p[1], p[2])
		d.Position = UDim2.fromScale(p[1], p[2])
		d.Parent = sg
	end
	sg.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	task.wait(0.5) -- máy quay đứng yên, dấu hiện lên màn hình
	local the = tostring(dong) .. "#" .. sbSoAnh
	if sk then
		local xong = false
		local ket = sk.OnClientEvent:Connect(function(t)
			if t == the then
				xong = true
			end
		end)
		sk:FireServer(the)
		local t0 = os.clock()
		while not xong and os.clock() - t0 < 15 do
			task.wait(0.05)
		end
		ket:Disconnect()
	end
	sg:Destroy()
end

local function tieuDe(chu: string)
	local td = manHinh:FindFirstChild("TieuDe") :: TextLabel
	local s = td:FindFirstChildOfClass("UIStroke") :: UIStroke
	td.Text = chu
	-- chữ tiêu đề kiểu kênh lớn: to, vàng chuyển cam, viền đậm, bật vào hơi nghiêng, vệt tỏa phía sau.
	-- Bề ngang tính theo khung 16:9 ở giữa (video cắt hai bên cửa sổ Studio) nên chữ không bị mất chữ ở mép.
	local vs = workspace.CurrentCamera.ViewportSize
	local rong = math.min(vs.X, vs.Y * 16 / 9) * 0.8
	local cao = math.min(vs.Y * 0.26, rong * 0.3)
	if not td:FindFirstChildOfClass("UIGradient") then
		local gr = Instance.new("UIGradient")
		gr.Color = ColorSequence.new(Color3.fromRGB(255, 240, 90), Color3.fromRGB(255, 140, 20))
		gr.Rotation = 90
		gr.Parent = td
		td.TextColor3 = Color3.new(1, 1, 1)
		s.Color = Color3.fromRGB(40, 20, 60)
	end
	s.Thickness = math.max(4, cao * 0.06)
	td.Size = UDim2.fromOffset(rong * 0.45, cao * 0.45)
	td.Rotation = -6
	if not SB and DienAnh.tocDo then
		pcall(DienAnh.tocDo, 2.2, "vang")
	end
	tween(td, { TextTransparency = 0, Size = UDim2.fromOffset(rong, cao), Rotation = -3 }, 0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(s, { Transparency = 0 }, 0.45)
	if SB then
		task.wait(0.5)
		if sbCho then
			sbChup(sbDongCuoi)
		end
	else
		task.wait(2)
	end
	if khongDau(chu) ~= "het" then
		tween(td, { TextTransparency = 1 }, 0.4)
		tween(s, { Transparency = 1 }, 0.4)
		task.wait(0.4)
	end
end

---------------------------------------------------------------- lời thoại
local T0 = os.clock()
local thoiLuong: { [any]: number } = {} -- độ dài file giọng của từng câu (do tool lồng tiếng tạo)
-- NGƯỜI NGHE cũng có mặt riêng (như kênh Zoomy): ai đang nói thì những người đứng gần MỖI NGƯỜI 1 biểu cảm
-- phản ứng khác nhau, theo cảm xúc người nói + nội dung câu (bị gọi tên, câu hỏi, từ khoá thắng/thua/bị bắt...).
-- Mặt do kịch bản ra lệnh riêng ("Nam: mặt sợ") được giữ, không bị phản ứng đè.
local PU_NHOM = {
	vui = { "cuoi", "vui", "cuoitoe", "matsao", "nhaymat" },
	ranh = { "nghingo", "tucgian", "khinhbi", "nhannho", "ngacnhien" },
	buon = { "buon", "sohai", "ngacnhien", "chan" },
	gian = { "sohai", "soc", "boiroi", "nhannho", "ngacnhien" },
	quyettam = { "quyettam", "matsao", "vui", "nghingo" },
	so = { "ngacnhien", "sohai", "boiroi", "hoangloan" },
	thuong = { "nghingo", "ngongac", "vui", "ngacnhien" },
	hoi = { "nghingo", "boiroi", "ngongac", "ngacnhien" },
}
-- câu nói thẳng vào mình (có tên mình trong câu)
local PU_GOI_TEN = {
	vui = { "xauho", "cuoitoe", "vui" },
	ranh = { "tucgian", "nhannho", "giandien" },
	buon = { "buon", "ngacnhien" },
	gian = { "hoangloan", "soc", "sohai" },
	quyettam = { "quyettam", "matsao", "ngacnhien" },
	so = { "sohai", "boiroi", "ngacnhien" },
	thuong = { "ngacnhien", "nghingo", "vui" },
	hoi = { "nghingo", "boiroi", "ngongac" },
}
-- từ khoá trong câu -> phản ứng ưu tiên (đặt lên đầu danh sách chọn)
local PU_TU_KHOA = {
	{ "buon cuoi", "cuoilan" }, { "nhay ga", "cuoilan" }, { "hai qua", "cuoilan" },
	{ "thang", "matsao" }, { "vuong mien", "matsao" }, { "phan thuong", "matsao" },
	{ "thua", "soc" }, { "bi bat", "soc" }, { "chet", "hoangloan" }, { "cuu", "hoangloan" },
	{ "kia", "ngacnhien" }, { "nhin", "ngacnhien" }, { "that sao", "ngacnhien" },
	{ "do ga", "tucgian" }, { "ngoc", "tucgian" }, { "an gian", "tucgian" },
}
local function nhomCx(k: string?, cau: string): string
	local hoi = string.find(cau, "?", 1, true) ~= nil
	if not k then
		return if hoi then "hoi" else "thuong"
	end
	if k == "quyettam" then
		return "quyettam"
	end
	local g = KhuonMat.goc(k) or k
	if g == "vui" or g == "cuoi" or g == "tim" then
		return "vui"
	elseif g == "nhamhiem" then
		return "ranh"
	elseif g == "buon" or g == "khoc" then
		return "buon"
	elseif g == "tucgian" then
		return "gian"
	elseif g == "sohai" or g == "ngacnhien" then
		return "so"
	end
	return if hoi then "hoi" else "thuong"
end
local function phanUngNghe(a: DienVien, loi: string, chiSo: number)
	if SB then
		return
	end
	local kNoi = a.head:GetAttribute("BieuCamRieng")
	local cau = khongDau(loi)
	local nhom = nhomCx(if type(kNoi) == "string" then kNoi else nil, loi)
	local uuTien: { string } = {}
	for _, tk in PU_TU_KHOA do
		if string.find(cau, tk[1], 1, true) and not table.find(uuTien, tk[2]) then
			table.insert(uuTien, tk[2])
		end
	end
	-- người nghe: đứng gần người nói, xếp theo khoảng cách
	local ds = {}
	for _, b in danhSach do
		if b ~= a and b.model.Parent and b.head.Parent then
			local d = (b.head.Position - a.head.Position).Magnitude
			if d < 60 then
				table.insert(ds, { b = b, d = d })
			end
		end
	end
	table.sort(ds, function(x, y)
		return x.d < y.d
	end)
	local daDung: { [string]: boolean } = {}
	if type(kNoi) == "string" then
		daDung[kNoi] = true -- người nghe không "nhại" y hệt mặt người nói
	end
	for i, x in ds do
		local b = x.b
		local lenh = b.head:GetAttribute("MatLenhLuc")
		local dangNoiB = b.head:GetAttribute("NoiLuc")
		local boQua = (typeof(lenh) == "number" and os.clock() - lenh < 8)
			or (typeof(dangNoiB) == "number" and os.clock() - dangNoiB < 0.5)
		if not boQua then
			local goiTen = string.find(cau, khongDau(b.ten), 1, true) ~= nil
			local chon: { string } = {}
			for _, k in uuTien do
				table.insert(chon, k)
			end
			for _, k in (if goiTen then PU_GOI_TEN[nhom] else PU_NHOM[nhom]) or PU_NHOM.thuong do
				if not table.find(chon, k) then
					table.insert(chon, k)
				end
			end
			-- mỗi người 1 mặt khác nhau: xoay vòng theo thứ tự người nghe + số câu, bỏ mặt người khác đã lấy
			local bd = (chiSo + i - 1) % #chon
			local k = chon[1]
			for j = 0, #chon - 1 do
				local thu = chon[((bd + j) % #chon) + 1]
				if not daDung[thu] then
					k = thu
					break
				end
			end
			if i <= #uuTien and not daDung[uuTien[i]] then
				k = uuTien[i] -- từ khoá nội dung thắng: người gần nhất phản ứng theo nội dung trước
			end
			daDung[k] = true
			-- phản ứng trễ 1 nhịp sau khi người kia mở lời (tự nhiên như đang nghe rồi mới đổi mặt)
			task.delay(0.3 + (i - 1) * 0.18, function()
				local l2 = b.head:GetAttribute("MatLenhLuc")
				local n2 = b.head:GetAttribute("NoiLuc")
				if (typeof(l2) == "number" and os.clock() - l2 < 8) or (typeof(n2) == "number" and os.clock() - n2 < 0.3) then
					return
				end
				pcall(KhuonMat.dat, b.head, k)
			end)
		end
	end
end

-- 2026-12-24: bỏ ô chữ thoại (khung trắng + tên người nói) trên đầu nhân vật. Vẫn giữ để tính nhịp chữ,
-- chỉ không hiện lên hình. Đổi thành true nếu muốn hiện lại.
local HIEN_BONG_THOAI = false
local anNgay: (DienVien, boolean) -> () -- khai báo trước (thân hàm ở phần dàn cảnh bên dưới)

local function noi(a: DienVien, cx: string?, loi: string, chiSo: number)
	-- 2026-12-24: người đang nói mà còn bị ẩn (vắng mặt / biến mất / chưa có mặt đầu shot) -> hiện lại cả người,
	-- không để máy quay vào một khuôn mặt lơ lửng không có thân
	if (a :: any)._an then
		anNgay(a, true)
	end
	if cx then
		KhuonMat.dat(a.head, cx)
	end
	pcall(phanUngNghe, a, loi, chiSo)
	local bb = a.head:FindFirstChild("BongThoai") :: BillboardGui?
	if not bb then
		local moi = Instance.new("BillboardGui")
		moi.Name = "BongThoai"
		moi.Size = UDim2.fromOffset(440, 120)
		moi.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
		moi.AlwaysOnTop = true
		moi.LightInfluence = 0
		moi.MaxDistance = 1000
		local khung = Instance.new("Frame")
		khung.Name = "Khung"
		khung.Size = UDim2.new(1, 0, 1, -20)
		khung.Position = UDim2.fromOffset(0, 20)
		khung.BackgroundColor3 = Color3.new(1, 1, 1)
		Instance.new("UICorner", khung).CornerRadius = UDim.new(0, 18)
		local vien = Instance.new("UIStroke")
		vien.Thickness = 3
		vien.Parent = khung
		local chu = Instance.new("TextLabel")
		chu.Name = "Chu"
		chu.BackgroundTransparency = 1
		chu.Size = UDim2.new(1, -28, 1, -16)
		chu.Position = UDim2.fromOffset(14, 10)
		chu.TextScaled = true
		chu.TextWrapped = true
		chu.Font = Enum.Font.GothamBold
		chu.TextColor3 = Color3.fromRGB(25, 25, 25)
		local gh = Instance.new("UITextSizeConstraint")
		gh.MaxTextSize = 30
		gh.Parent = chu
		chu.Parent = khung
		khung.Parent = moi
		local ten = Instance.new("TextLabel")
		ten.Name = "Ten"
		ten.Size = UDim2.fromOffset(150, 34)
		ten.Position = UDim2.fromOffset(14, 0)
		ten.BackgroundColor3 = a.mauTen
		ten.TextColor3 = Color3.new(1, 1, 1)
		ten.Font = Enum.Font.FredokaOne
		ten.TextScaled = true
		ten.Text = a.ten
		ten.ZIndex = 3
		Instance.new("UICorner", ten).CornerRadius = UDim.new(0, 10)
		local tv = Instance.new("UIStroke")
		tv.Thickness = 2.5
		tv.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		tv.Parent = ten
		ten.Parent = moi
		moi.Parent = a.head
		bb = moi
	end
	assert(bb)
	local chu = (bb:FindFirstChild("Khung") :: Frame):FindFirstChild("Chu") :: TextLabel
	chu.Text = loi
	chu.MaxVisibleGraphemes = 0
	bb.Enabled = HIEN_BONG_THOAI

	print(string.format("[THOAI] %d | %.2f | %s | %s", chiSo, os.clock() - T0, a.ten, loi))
	if SB then
		-- storyboard: hiện đủ câu, miệng đang nói, chụp nếu shot chưa có ảnh, rồi đi tiếp ngay
		chu.MaxVisibleGraphemes = -1
		KhuonMat.noi(a.head, true)
		if sbCho then
			sbChup(sbDongCuoi)
		else
			task.wait(0.35)
		end
		KhuonMat.noi(a.head, false)
		bb.Enabled = false
		return
	end
	local soKyTu = utf8.len(loi) or #loi
	local thoiGian = math.clamp(soKyTu * 0.065 + 1.1, 1.8, 9)
	local giong = thoiLuong[chiSo] or thoiLuong[tostring(chiSo)]
	local heSoChu = 0.55
	if giong then
		-- có giọng đọc: nói đúng bằng độ dài giọng, chữ chạy hết khi giọng gần xong
		heSoChu = (giong * 0.85) / (giong + 0.4)
		thoiGian = giong + 0.4
	end
	local batDau = os.clock()
	local dangNoi = true
	-- nhép miệng THEO GIỌNG THẬT: tool đo độ to file giọng -> chuỗi mức miệng (1 ngậm..4 rộng) mỗi 1/fps giây.
	-- Miệng mở đúng lúc phát âm, khép lúc ngắt hơi, khớp với tiếng trong video. Không có thì nhép đều như cũ.
	local tlAny = thoiLuong :: any
	local nhepDs = type(tlAny.nhep) == "table" and tlAny.nhep or nil
	local nhep = nhepDs and (nhepDs[chiSo] or nhepDs[tostring(chiSo)])
	local nhepFps = tonumber(tlAny.nhep_fps) or 15
	task.spawn(function()
		if type(nhep) == "string" and #nhep > 0 and KhuonMat.nhep then
			local truoc = 0
			while dangNoi do
				local i = math.floor((os.clock() - batDau) * nhepFps) + 1
				local m = tonumber(string.sub(nhep, i, i)) or 1
				if m ~= truoc then
					KhuonMat.nhep(a.head, m)
					truoc = m
				end
				task.wait()
			end
			KhuonMat.nhep(a.head, 1)
			return
		end
		local mo = false
		while dangNoi do
			mo = not mo
			KhuonMat.noi(a.head, mo)
			task.wait(0.11)
		end
		KhuonMat.noi(a.head, false)
	end)
	while os.clock() - batDau < thoiGian do
		local k = (os.clock() - batDau) / (thoiGian * heSoChu)
		chu.MaxVisibleGraphemes = math.min(soKyTu, math.floor(k * soKyTu + 1))
		if giong then
			if os.clock() - batDau >= giong then
				dangNoi = false
			end
		elseif k >= 1 then
			dangNoi = false
		end
		task.wait()
	end
	dangNoi = false
	chu.MaxVisibleGraphemes = -1
	bb.Enabled = false
end

---------------------------------------------------------------- hành động
local dungDay: (DienVien) -> ()

local function quayVe(a: DienVien, diem: Vector3, tg: number?)
	local p = a.root.Position
	local d = phang(diem - p)
	if d.Magnitude < 0.05 then
		return
	end
	doi(tween(a.root, { CFrame = CFrame.lookAt(p, p + d) }, tg or 0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
end

-- nửa bề ngang thân (tay, vai, bụng; không tính phụ kiện như cánh, mũ) để đứng cạnh nhau không xuyên người
local nuaRongCache: { [any]: number } = {}
local function nuaRong(a: DienVien): number
	local c = nuaRongCache[a]
	if c then
		return c
	end
	local r = a.root
	local m = 0
	for _, p in a.model:GetChildren() do
		if p:IsA("BasePart") and p ~= r then
			local l = r.CFrame:PointToObjectSpace(p.Position)
			m = math.max(m, math.abs(l.X) + math.max(p.Size.X, p.Size.Z) / 2)
		end
	end
	m = math.clamp(if m > 0 then m else 1.5, 1.1, 4.5)
	nuaRongCache[a] = m
	return m
end
local function khoangCan(a: DienVien, b: DienVien): number
	return nuaRong(a) + nuaRong(b) + 1.3 -- chừa chỗ cho tay vung khi diễn
end
-- chỗ đứng có bị vật của bối cảnh chiếm không (cột, cọc, quầy...; bỏ qua mặt sàn, vạch sơn)
-- chỗ p có đất để đứng không (không ra ngoài mép vách, mép bục, hố): mặt đất phải gần độ cao điểm hẹn
local function coDat(p: Vector3, yRef: number): boolean
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = if HanhDong.khongPhaiNen then HanhDong.khongPhaiNen()
		else { workspace:FindFirstChild("DienVien") :: Instance }
	rp.RespectCanCollide = true
	local kq = workspace:Raycast(Vector3.new(p.X, yRef + 4.5, p.Z), Vector3.new(0, -9, 0), rp)
	return kq ~= nil and math.abs(kq.Position.Y - yRef) < 2.2
end
local dongHoPhim = os.clock()
-- trượt nhẹ (sửa lún / lơ lửng / chồng người). KHÔNG dùng Tween: tween giữ đích cũ và ghi đè CFrame suốt
-- 0.25 s -> nếu đúng lúc đó diễn viên được đặt sang chỗ khác (vào bối cảnh mới, "đứng ở", CUT) thì tween kéo
-- họ VỀ CHỖ CŨ (2026-12-22: cả nhóm kẹt ở sân bóng rổ, Mai đi bộ 4400 stud xuyên hàng rào sang bối cảnh mới).
-- Ở đây tự dừng ngay khi có ai khác dời diễn viên, hoặc khi có lệnh trượt mới.
local function truotToi(a: DienVien, p: Vector3)
	local dn = a :: any
	local the = {}
	dn._truot = the
	local p0 = a.root.Position
	local daDat = p0
	task.spawn(function()
		local t = 0
		while t < 0.25 do
			t += math.min(RunService.Heartbeat:Wait(), 0.1)
			if dn._truot ~= the or (a.root.Position - daDat).Magnitude > 0.05 then
				return -- lệnh khác đã dời diễn viên: bỏ, không kéo về
			end
			local k = 1 - (1 - math.min(t / 0.25, 1)) ^ 2
			daDat = p0:Lerp(p, k)
			a.root.CFrame = CFrame.new(daDat) * (a.root.CFrame - a.root.Position)
		end
		if dn._truot == the then
			dn._truot = nil
		end
	end)
end
-- huỷ mọi lần trượt đang dở (gọi trước khi đặt diễn viên sang chỗ mới)
local function huyTruot(a: DienVien)
	(a :: any)._truot = nil
end

local function biVatChan(a: DienVien, p: Vector3): boolean
	if not boiCanh then
		return false
	end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = { boiCanh }
	op.RespectCanCollide = false
	-- hộp vuông đủ bề ngang thân: người quay hướng nào vai cũng không chạm tường, cột
	local w = math.max(1.6, nuaRong(a) * 1.8)
	for _, q in workspace:GetPartBoundsInBox(CFrame.new(p + Vector3.new(0, 3, 0)), Vector3.new(w, 4.4, w), op) do
		local dangCam = false
		for vat in theoDau do
			if q == vat or q:IsDescendantOf(vat) then
				dangCam = true
				break
			end
		end
		-- cỏ, hoa, sợi trang trí nhỏ không va chạm: không phải vật cản
		local nhoTrangTri = q:IsA("BasePart") and not q.CanCollide and q.Size.X * q.Size.Y * q.Size.Z < 0.6
		if not dangCam and not nhoTrangTri and q:IsA("BasePart") and q.Transparency < 0.9 and q.CanQuery then
			local cf, sz = q.CFrame, q.Size
			local cao = math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z
			if q.Position.Y + cao / 2 > p.Y + 0.75 and q.Position.Y - cao / 2 < p.Y + 5.4 then
				return true
			end
		end
	end
	return false
end

local function diChuyen(a: DienVien, chan: Vector3, toc: number, anim: string)
	if a.trangThai == "nam" then
		dungDay(a)
	end
	HanhDong.datLai(a)
	-- đang ngồi trên xe: xe chạy theo, chân không bước
	local haXe = (a :: any).haXe or 0
	if (a :: any).trenXe then
		anim = "idle"
		toc = math.max(toc * 1.5, 11)
	end
	local dich = chan + Vector3.new(0, a.caoGoc - haXe, 0)
	local p = a.root.Position
	if phang(dich - p).Magnitude < 0.3 then
		return
	end
	huyTruot(a)
	-- đích quá xa (mốc thuộc bối cảnh khác, cách hàng nghìn stud): KHÔNG đi bộ xuyên rào/tường/cả bản đồ,
	-- đặt thẳng tới nơi (như một cú CUT) - đúng vật lý hơn là đi xuyên mọi thứ dọc đường
	if phang(dich - p).Magnitude > 120 then
		print(string.format("[SUA DIEN] %.1f | %s | đích xa %.0f stud -> đặt tới nơi, không đi xuyên vật", os.clock() - dongHoPhim, a.ten, phang(dich - p).Magnitude))
		local ve = phang(dich - p).Unit
		a.root.CFrame = CFrame.lookAt(dich, dich + ve)
		a.trangThai = if chan.Y >= DINH_Y - 0.5 then "tren" else "dung"
		nen(a, "idle")
		return
	end
	local truoc = a.trangThai
	a.trangThai = if chan.Y >= DINH_Y - 0.5 then "tren" else "dung"
	-- đi vòng qua tường, vật và người khác thay vì đi xuyên
	local duong = { dich }
	if truoc == "dung" and a.trangThai == "dung" and HanhDong.timDuong then
		local ok, kq = pcall(HanhDong.timDuong, a, p, dich)
		if ok and type(kq) == "table" and #kq > 0 then
			duong = kq
		elseif not ok then
			warn("[PHIM] Lỗi tìm đường: " .. tostring(kq))
		end
	end
	-- đi liền một mạch theo cả đường: tăng tốc lúc đầu, phanh êm lúc tới, bo góc thay vì dừng lại quay,
	-- nhịp chân khớp tốc độ thật (không trượt chân), chạy thì chồm người về trước
	local diem = { a.root.Position }
	for _, q in duong do
		if (q - diem[#diem]).Magnitude > 0.05 then
			table.insert(diem, q)
		end
	end
	local moc = { 0 }
	for i = 2, #diem do
		moc[i] = moc[i - 1] + (diem[i] - diem[i - 1]).Magnitude
	end
	local L = moc[#diem]
	if #diem < 2 or L < 0.05 then
		nen(a, "idle")
		return
	end
	local function viTri(s: number): Vector3
		s = math.clamp(s, 0, L)
		for i = 2, #diem do
			if s <= moc[i] or i == #diem then
				local d = moc[i] - moc[i - 1]
				return diem[i - 1]:Lerp(diem[i], if d > 0 then (s - moc[i - 1]) / d else 1)
			end
		end
		return diem[#diem]
	end
	local h0 = phang(diem[2] - diem[1])
	local huong = if h0.Magnitude > 0.05 then h0.Unit else phang(a.root.CFrame.LookVector).Unit
	do -- quay người về hướng đi (nhanh, dứt khoát)
		local p0 = a.root.Position
		local g = math.deg(math.acos(math.clamp(phang(a.root.CFrame.LookVector).Unit:Dot(huong), -1, 1)))
		if g > 20 then
			doi(tween(a.root, { CFrame = CFrame.lookAt(p0, p0 + huong) }, 0.06 + g / 1500, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
		end
	end
	local tyLe = math.max(0.5, (a.caoGoc - 1) / 2) -- nhân vật to/nhỏ: sải chân dài/ngắn
	local chuan = (if anim == "run" then 16 else 8) * tyLe -- tốc độ mà animation gốc bước vừa khít
	nen(a, anim, 0.3)
	local tr = if ANIM_ID[anim] then track(a, anim) else nil
	local tangToc = toc / (if anim == "run" then 0.22 else 0.16)
	local phanh = toc / (if anim == "run" then 0.28 else 0.2)
	local chom = if anim == "run" then 7 else 2
	local s, v = 0, 0
	;(a :: any)._dangDi = true
	local lech = Vector3.zero -- dạt ngang để không chạy xuyên người khác (song song, đứng chắn đường)
	-- CẮT NHẢY như video kênh lớn: không để người xem nhìn một nhân vật đi bộ dài. Quãng đi quá ~3 giây thì
	-- đi 1,2 giây rồi cắt máy, nhân vật đã ở gần đích (còn ~1,2 giây cuối để tới nơi).
	local tDi, daNhay = 0, false
	local nhayDuoc = not SB and not (a :: any).trenXe and L / math.max(toc, 1) > 3
	while s < L - 0.01 do
		local dt = math.min(RunService.Heartbeat:Wait(), 0.1)
		local vMax = math.min(toc, math.sqrt(2 * phanh * (L - s)) + 1)
		v = if v < vMax then math.min(vMax, v + tangToc * dt) else vMax
		s = math.min(L, s + v * dt)
		tDi += dt
		if nhayDuoc and not daNhay and tDi > 1.2 and L - s > toc * 1.8 then
			daNhay = true
			s = L - toc * 1.2
			snap = true
			print(string.format("[PHIM] CAT NHAY | %s | quãng %.0f stud", a.ten, L))
		end
		local pos = viTri(s)
		do
			local ngang = Vector3.new(-huong.Z, 0, huong.X)
			local can = Vector3.zero
			for _, b in danhSach do
				if b ~= a and b.coMat and not (b :: any)._an then
					local d = phang(pos + lech - b.root.Position)
					local kc = khoangCan(a, b)
					if d.Magnitude < kc then
						local ben = if d:Dot(ngang) >= 0 then 1 else -1
						can += ngang * ben * (kc - d.Magnitude)
					end
				end
			end
			lech = (lech + can * math.min(1, dt * 20)) * (1 - math.min(1, dt * 0.8))
			if lech.Magnitude > 4 then
				lech = lech.Unit * 4
			end
			-- 2026-12-22: dạt ngang né người KHÔNG được đẩy vào cột, tường (trước đây né người thì tay quệt xuyên cột cổng)
			if lech.Magnitude > 0.05 then
				local thu = lech
				for _ = 1, 4 do
					if not biVatChan(a, Vector3.new(pos.X + thu.X, pos.Y - a.caoGoc, pos.Z + thu.Z)) then
						break
					end
					thu *= 0.5
				end
				if thu.Magnitude < lech.Magnitude * 0.07 then
					thu = Vector3.zero
				end
				lech = thu
			end
			pos += lech * math.clamp((L - s) / 3, 0, 1)
		end
		if not (a :: any).trenXe then
			local gy = HanhDong.matDat(pos)
			if math.abs(gy + a.caoGoc - pos.Y) < 4 then
				pos = Vector3.new(pos.X, gy + a.caoGoc, pos.Z)
			end
		end
		-- nhìn trước một đoạn để bo cua từ trước khi tới góc
		local toi = phang(viTri(s + math.max(1.5, v * 0.2)) - pos)
		if toi.Magnitude > 0.05 then
			huong = huong:Lerp(toi.Unit, 1 - math.exp(-dt * 12))
			if huong.Magnitude < 0.01 then
				huong = toi.Unit
			end
			huong = huong.Unit
		end
		local k = math.clamp(v / toc, 0, 1)
		a.root.CFrame = CFrame.lookAt(pos, pos + huong) * CFrame.Angles(math.rad(-chom * k), 0, 0)
		if tr then
			tr:AdjustSpeed(math.clamp(v / chuan, 0.35, 1.6))
		end
	end
	local cuoi = diem[#diem]
	if not (a :: any).trenXe then
		local gy = HanhDong.matDat(cuoi)
		if math.abs(gy + a.caoGoc - cuoi.Y) < 4 then
			cuoi = Vector3.new(cuoi.X, gy + a.caoGoc, cuoi.Z)
		end
	end
	a.root.CFrame = CFrame.lookAt(cuoi, cuoi + huong)
	;(a :: any)._dangDi = false
	nen(a, "idle")
end

-- LỚP BẢO VỆ (2026-12-16): khi nhân vật đứng yên (không đi, không đang làm hành động),
-- 10 lần/giây kiểm tra: chân phải chạm đất, thân không lọt vào đồ vật, không chồng lên người khác.
-- Sai thì sửa êm (trượt 0.25 s) và ghi "[SUA DIEN]" ra Output để biết cảnh nào hay lỗi.
local function dangRanh(a: DienVien): boolean
	local da = a :: any
	return a.coMat == true and not da._an and (a.trangThai == "dung" or a.trangThai == "tren") and not da._dangDi and (da._ddLam or 0) == 0
		and not da._dangLam and not da._haThap and not da.trenXe and not da._coDang and not da._xepMay
		and os.clock() - (da._nghiLuc or 0) > 0.6
end
local choTrongBV: any = nil -- gán sau khi có choTrong
local function baoVeMotLan()
	for i, a in danhSach do
		local dn = a :: any
		-- đang nằm (ngã, ngất, ăn vạ...) mà rảnh: thân phải vừa chạm đất, không lún sàn, không lơ lửng
		if a.trangThai == "nam" and a.coMat and not dn._an and not dn._dangDi and (dn._ddLam or 0) == 0
			and os.clock() - (dn._nghiLuc or 0) > 0.6 and HanhDong.satDat then
			local l = HanhDong.satDat(a, 0.2)
			if l ~= 0 then
				print(string.format("[SUA DIEN] %.1f | %s | nằm %s %.2f", os.clock() - dongHoPhim, a.ten, if l > 0 then "lún" else "lơ lửng", math.abs(l)))
				dn._nghiLuc = os.clock()
			end
			continue
		end
		if dangRanh(a) then
			local da = a :: any
			local p = a.root.Position
			local chan = p - Vector3.new(0, a.caoGoc, 0)
			local gy = HanhDong.matDat(p)
			local lech = chan.Y - gy
			if math.abs(lech) > 0.2 and math.abs(lech) < 6 then
				print(string.format("[SUA DIEN] %.1f | %s | %s %.2f", os.clock() - dongHoPhim, a.ten, if lech > 0 then "lơ lửng" else "lún", math.abs(lech)))
				truotToi(a, Vector3.new(p.X, gy + a.caoGoc, p.Z))
				da._nghiLuc = os.clock()
				continue
			end
			if a.trangThai == "tren" then
				continue -- trên đỉnh chỉ sửa chân chạm mặt đá, không dời chỗ
			end
			local san = Vector3.new(p.X, gy, p.Z)
			local loi: string? = nil
			if biVatChan(a, san) then
				loi = "xuyên vật"
			else
				for j, b in danhSach do
					-- chỉ xét người kia cũng đang đứng yên: người đang chạy ngang qua đã có phần né khi đi
					if j > i and dangRanh(b) and b.trangThai ~= "leo" then
						if phang(chanCua(b) - san).Magnitude < khoangCan(a, b) - 1.0 then
							loi = "chồng lên " .. b.ten
							break
						end
					end
				end
			end
			if loi and choTrongBV then
				local moi = choTrongBV(a, san)
				if phang(moi - san).Magnitude > 0.3 then
					print(string.format("[SUA DIEN] %.1f | %s | %s -> dời %.1f stud", os.clock() - dongHoPhim, a.ten, loi, phang(moi - san).Magnitude))
					truotToi(a, Vector3.new(moi.X, HanhDong.matDat(moi) + a.caoGoc, moi.Z))
					da._nghiLuc = os.clock()
				end
			end
		end
	end
end

-- chỗ đứng đã giữ của từng diễn viên (để nhiều người cùng tới một nơi không đứng chồng lên nhau)
local giuCho: { [DienVien]: Vector3 } = {}
local function choTrong(a: DienVien, diem: Vector3, boQuaGoc: boolean?): Vector3
	local tu = phang(a.root.Position - diem)
	local ve = if tu.Magnitude > 0.1 then tu.Unit else Vector3.new(0, 0, 1)
	local ngang = Vector3.new(-ve.Z, 0, ve.X)
	local K = math.max(3.3, nuaRong(a) * 2 + 0.8)
	local oCho = { Vector3.zero, ngang * K, -ngang * K, ve * K, ve * K + ngang * K, ve * K - ngang * K, ngang * 2 * K, -ngang * 2 * K, ve * 2 * K }
	for _, o in oCho do
		local p = diem + o
		local ranh = true
		for _, b in danhSach do
			if b ~= a and b.coMat then
				local pb = giuCho[b] or chanCua(b)
				local can = khoangCan(a, b)
				if phang(pb - p).Magnitude < can or phang(chanCua(b) - p).Magnitude < can then
					ranh = false
					break
				end
			end
		end
		if ranh and ((o == Vector3.zero and not boQuaGoc) or (coDat(p, diem.Y) and not biVatChan(a, p))) then
			return p
		end
	end
	return diem
end

choTrongBV = function(a: DienVien, p: Vector3): Vector3
	return choTrong(a, p, true)
end

local function diToi(a: DienVien, ten: string, toc: number, anim: string)
	local diem, b = timDiem(a, ten)
	if not diem then
		return
	end
	if b then
		local tu = phang(a.root.Position - diem)
		local huong = if tu.Magnitude > 0.1 then tu.Unit else Vector3.new(0, 0, 1)
		giuCho[a] = nil
		-- người to (Bảo...) đứng xa hơn một chút: tay chạm được nhưng thân không chồng lên nhau
		diChuyen(a, diem + huong * math.max(4.2, khoangCan(a, b) - 0.6), toc, anim)
		quayVe(a, b.root.Position, 0.2)
	else
		local cho = choTrong(a, diem)
		giuCho[a] = cho
		diChuyen(a, cho, toc, anim)
		if phang(cho - diem).Magnitude > 0.5 then
			quayVe(a, diem, 0.2)
		end
	end
end

-- mặt tường thật (đá, rêu, mấu leo nhô ra) trong khoảng cao y0..y1 quanh x: lấy chỗ nhô ra nhiều nhất
-- 2026-12-22: dò rộng bằng CẢngang vai + tay (±1.8), dày 0.5 stud: trước chỉ dò ±0.9 mỗi 1 stud nên
-- hòn đá nhô cạnh vai/tay bị bỏ sót -> tay, tóc lọt vào đá khi leo
local function matTuongZ(x: number, y0: number, y1: number): number
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { phim }
	local z = MAT_TUONG_Z
	local lo, hi = math.min(y0, y1), math.max(y0, y1)
	for y = lo, hi, 0.5 do
		for _, dx in { -1.8, -1.2, -0.6, 0, 0.6, 1.2, 1.8 } do
			local kq = workspace:Raycast(Vector3.new(x + dx, y, MAT_TUONG_Z + 8), Vector3.new(0, 0, -9), rp)
			local q = kq and kq.Instance
			if q and q.Transparency < 0.9 and not q:FindFirstAncestor("TrungVang") and q.Name ~= "TrungVang"
				and not (q:IsA("BasePart") and not q.CanCollide and q.Size.X * q.Size.Y * q.Size.Z < 0.6)
				and kq.Position.Z < MAT_TUONG_Z + 3.5 then -- vật đứng xa trước vách (biển, cây) không phải mặt đá
				z = math.max(z, kq.Position.Z)
			end
		end
	end
	return z
end
local function cfLeo(x: number, yRoot: number, zTuong: number?): CFrame
	-- 1.6: thân + tay vươn tới trong tư thế leo chạm sát mặt đá nhưng không lọt vào
	local p = Vector3.new(x, yRoot, (zTuong or MAT_TUONG_Z) + 1.6)
	return CFrame.lookAt(p, p - Vector3.new(0, 0, 5))
end

local function leoToi(a: DienVien, yChan: number)
	if a.trangThai == "nam" then
		dungDay(a)
	end
	local p = a.root.Position
	if a.trangThai ~= "leo" then
		if p.Z > MAT_TUONG_Z + 4.5 then
			diChuyen(a, Vector3.new(p.X, DAT_Y, MAT_TUONG_Z + 3), 16, "run")
			p = a.root.Position
		end
		local z0 = matTuongZ(p.X, p.Y - a.caoGoc + 0.5, p.Y + a.caoGoc + 1.5)
		doi(tween(a.root, { CFrame = cfLeo(p.X, p.Y, z0) }, 0.25))
		a.trangThai = "leo"
	end
	p = a.root.Position
	local dichY = yChan + a.caoGoc
	-- cả đoạn leo giữ cách mặt đá nhô ra nhiều nhất (thân không lọt vào đá)
	-- tới tận tay giơ qua đầu (đầu + 1 thân)
	local zT = matTuongZ(p.X, math.min(p.Y, dichY) - a.caoGoc + 0.5, math.max(p.Y, dichY) + a.caoGoc + 1.5)
	nen(a, "climb", 1)
	doi(tween(a.root, { CFrame = cfLeo(p.X, dichY, zT) }, math.abs(dichY - p.Y) / 6.5))
	nen(a, "climb", 0) -- giữ tư thế bám tường
end

local function leoDinh(a: DienVien)
	leoToi(a, DINH_Y - a.caoGoc - 0.5)
	local p = a.root.Position
	local dinh = Vector3.new(p.X, DINH_Y + 6, MAT_TUONG_Z - 2.5)
	local tren = Vector3.new(p.X, HanhDong.matDat(dinh) + a.caoGoc, MAT_TUONG_Z - 2.5)
	nen(a, nil)
	dien(a, "jump")
	-- trèo qua mép: lên cao hơn mép đá trước (giữ khoảng cách mặt vách), rồi mới bước vào mặt đỉnh, không cắt chéo qua đá
	local qua = Vector3.new(p.X, tren.Y + 1.6, p.Z) -- cao hơn mép đá cả tay buông (trước 0.9: tay quệt qua tầng đá)
	doi(tween(a.root, { CFrame = CFrame.lookAt(qua, qua - Vector3.new(0, 0, 5)) }, 0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	doi(tween(a.root, { CFrame = CFrame.lookAt(tren, tren - Vector3.new(0, 0, 5)) }, 0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
	a.trangThai = "tren"
	doi(tween(a.root, { CFrame = CFrame.lookAt(tren, tren + Vector3.new(0, 0, 5)) }, 0.3))
	nen(a, "idle")
end

local function roi(a: DienVien)
	if a.trangThai == "nam" then
		return
	end
	local cfDau = a.root.CFrame
	local p = cfDau.Position
	local lui: Vector3
	-- trên vách / đang leo: chỗ đá nhô ra nhiều nhất từ chân tới đầu, người phải ra khỏi đó rồi mới rơi
	local ra: number? = nil
	if a.trangThai == "leo" or a.trangThai == "tren" then
		local yDat = HanhDong.matDat(Vector3.new(p.X, DAT_Y + 8, MAT_TUONG_Z + 7))
		ra = math.max(matTuongZ(p.X, yDat + 0.5, p.Y + 1.5), MAT_TUONG_Z) + nuaRong(a) + 1.2
	end
	if a.trangThai == "leo" then
		lui = Vector3.new(0, 0, math.max(5, (ra :: number) + 1.5 - p.Z))
	elseif a.trangThai == "tren" then
		-- đứng trên đỉnh: ngã ra khỏi mép trước, xuống đất trước chân tường (không ngã xuống mặt đỉnh)
		lui = Vector3.new(0, 0, math.max((MAT_TUONG_Z + 4), (ra :: number) + 1.5) - p.Z)
	else
		local lv = phang(cfDau.LookVector)
		lui = if lv.Magnitude > 0.01 then -lv.Unit * 2.5 else Vector3.new(0, 0, 2.5)
	end
	local dich = Vector3.new(p.X, HanhDong.matDat(p + lui) + 0.8, p.Z) + lui
	local xoayDau = cfDau - p
	local xoayCuoi = xoayDau * CFrame.Angles(math.rad(90), 0, 0)
	a.trangThai = "nam"
	nen(a, "fall")
	if ra and p.Z < ra then
		-- nhún bật ra khỏi mép đá (cung nhỏ), không cắt chéo qua đá
		local tu, toi = p, Vector3.new(p.X, p.Y + 1.2, ra)
		local bd0 = os.clock()
		while true do
			local k = math.min((os.clock() - bd0) / 0.3, 1)
			local pos = tu:Lerp(toi, k) + Vector3.new(0, math.sin(k * math.pi) * 1.3, 0)
			a.root.CFrame = CFrame.new(pos) * xoayDau
			if k >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		p = toi
	end
	do
		local cfCu = a.root.CFrame
		a.root.CFrame = CFrame.new(dich) * xoayCuoi
		local thap = if HanhDong.dayThan then HanhDong.dayThan(a) else math.huge
		a.root.CFrame = cfCu
		if thap < math.huge then
			local lech = (dich.Y - 0.8 + 0.05) - thap
			if math.abs(lech) < 5 then
				dich += Vector3.new(0, lech, 0)
			end
		end
	end
	local cao = p.Y - dich.Y
	local tg = math.max(0.5, math.sqrt(2 * math.max(cao, 0) / 70))
	local bd = os.clock()
	while true do
		local k = math.min((os.clock() - bd) / tg, 1)
		local pos = Vector3.new(p.X + (dich.X - p.X) * k, p.Y + (dich.Y - p.Y) * k * k, p.Z + (dich.Z - p.Z) * k)
		a.root.CFrame = CFrame.new(pos) * xoayDau:Lerp(xoayCuoi, math.min(k * 1.4, 1))
		if k >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	nen(a, nil)
	if HanhDong.satDat then
		HanhDong.satDat(a, 0.08)
	end
	rungCamera(0.35, 0.8)
	chuBay(dich + Vector3.new(0, 1.5, 0), "BỊCH!", Color3.fromRGB(255, 200, 60))
	task.wait(0.4)
end

dungDay = function(a: DienVien)
	if a.trangThai ~= "nam" then
		return
	end
	local cf = a.root.CFrame
	local p = cf.Position
	local nhin = phang(-cf.UpVector)
	if nhin.Magnitude < 0.01 then
		nhin = Vector3.new(0, 0, -1)
	end
	local dung = Vector3.new(p.X, HanhDong.matDat(p) + a.caoGoc, p.Z)
	dien(a, "jump")
	if HanhDong.chuyenSatDat then
		-- đứng dậy: từng khung hình không để đầu / tay quét xuống dưới đất
		HanhDong.chuyenSatDat(a, CFrame.lookAt(dung, dung + nhin), 0.4, Enum.EasingStyle.Back)
	else
		doi(tween(a.root, { CFrame = CFrame.lookAt(dung, dung + nhin) }, 0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
	end
	a.trangThai = "dung"
	nen(a, "idle")
end

local function tat(a: DienVien, b: DienVien)
	local pa, pb = a.root.Position, b.root.Position
	local ben = if pa.X >= pb.X then 1 else -1
	local truoc: CFrame
	if b.trangThai == "leo" then
		if a.trangThai ~= "leo" then
			leoToi(a, pb.Y - b.caoGoc)
		end
		local yRoot = pb.Y - b.caoGoc + a.caoGoc
		nen(a, "climb", 1.5)
		local dich = cfLeo(pb.X + ben * 2.6, yRoot)
		doi(tween(a.root, { CFrame = dich }, ((dich.Position - a.root.Position).Magnitude) / 9))
		nen(a, "climb", 0)
		truoc = a.root.CFrame
	else
		local diem = chanCua(b)
		local tu = phang(pa - pb)
		local huong = if tu.Magnitude > 0.1 then tu.Unit else Vector3.new(1, 0, 0)
		diChuyen(a, diem + huong * 2.8, 16, "run")
		truoc = a.root.CFrame
	end
	quayVe(a, b.root.Position, 0.12)
	if not (HanhDong.tat and HanhDong.tat(a)) then
		dien(a, "tat2", 1.3)
	end
	task.wait(0.3)
	chuBay(b.head.Position + Vector3.new(0, 0.5, 0), "BỐP!", Color3.fromRGB(255, 70, 70), 260)
	rungCamera(0.3, 1)
	local bc = b.root.CFrame
	local day = Vector3.new(-ben, 0, 0) * 1.3
	doi(tween(b.root, { CFrame = bc + day }, 0.07))
	doi(tween(b.root, { CFrame = bc }, 0.25))
	task.wait(0.3)
	if a.trangThai == "leo" then
		doi(tween(a.root, { CFrame = truoc }, 0.15))
	end
end

local TEN_DAO_CU = { thung = "Thung", ["thung go"] = "Thung", chuoi = "Chuoi", ["vo chuoi"] = "Chuoi", ["qua chuoi"] = "Chuoi", de = "De", ["cai de"] = "De" }

local function nem(a: DienVien, tenDo: string, b: DienVien)
	local mau = DaoCu:FindFirstChild(TEN_DAO_CU[tenDo] or "")
	if not mau then
		warn("[PHIM] Không có đạo cụ: " .. tenDo)
		return
	end
	quayVe(a, b.root.Position, 0.15)
	dien(a, "slash", 1.3)
	task.wait(0.2)
	local vat = mau:Clone() :: Model
	vat.Parent = workspace
	;(a :: any)._vatBay = vat -- góc "bám vật bay" chạy theo
	local dau = a.root.Position + a.root.CFrame.LookVector * 1.5 + Vector3.new(0, 1.5, 0)
	local tg = math.clamp((b.head.Position - dau).Magnitude / 28, 0.6, 1.3)
	local bd = os.clock()
	local dich = b.head.Position
	while true do
		local k = math.min((os.clock() - bd) / tg, 1)
		dich = b.head.Position
		local pos = dau:Lerp(dich, k) + Vector3.new(0, math.sin(k * math.pi) * 5, 0)
		vat:PivotTo(CFrame.new(pos) * CFrame.Angles(k * 9, k * 6, 0))
		if k >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	chuBay(dich + Vector3.new(0, 1, 0), "BOONG!", Color3.fromRGB(255, 230, 60), 260)
	rungCamera(0.35, 1.2)
	task.spawn(function()
		local p0 = vat:GetPivot()
		local _, coVat = vat:GetBoundingBox()
		local diemRoi = Vector3.new(p0.Position.X, p0.Position.Y, p0.Position.Z + 4)
		local den = Vector3.new(diemRoi.X, HanhDong.matDat(diemRoi) + coVat.Y / 2, diemRoi.Z)
		local t2 = math.max(0.4, math.sqrt(2 * math.max(p0.Position.Y - den.Y, 0) / 70))
		local b2 = os.clock()
		while true do
			local k = math.min((os.clock() - b2) / t2, 1)
			local pos = Vector3.new(p0.Position.X, p0.Position.Y + (den.Y - p0.Position.Y) * k * k, p0.Position.Z + (den.Z - p0.Position.Z) * k)
			vat:PivotTo(CFrame.new(pos) * CFrame.Angles(k * 5, 0, k * 3))
			if k >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		task.wait(3)
		vat:Destroy()
	end)
end

local function dichChuyen(a: DienVien, ten: string)
	local diem = timDiem(a, ten)
	if not diem then
		return
	end
	khoi(a.root.Position - Vector3.new(0, 2, 0))
	task.wait(0.15)
	local xoay = a.root.CFrame - a.root.Position
	if a.trangThai == "nam" or a.trangThai == "leo" then
		xoay = CFrame.new()
	end
	a.root.CFrame = CFrame.new(diem + Vector3.new(0, a.caoGoc, 0)) * xoay
	a.trangThai = if diem.Y >= DINH_Y - 0.5 then "tren" else "dung"
	nen(a, "idle")
	khoi(diem)
	task.wait(0.5)
end

-- cầm một đồ vật trong bối cảnh (thư mục DoVat, đặt tên theo TenViet) hoặc trứng vàng
local function camDo(a: DienVien, ten: string)
	local k = khongDau(ten)
	local vat: Instance? = nil
	local function tim(thuMuc: Instance?)
		if not thuMuc or vat then
			return
		end
		for _, o in thuMuc:GetChildren() do
			if khongDau(o:GetAttribute("TenViet") or o.Name) == k then
				vat = o
				return
			end
		end
	end
	tim(boiCanh:FindFirstChild("DoVat"))
	if not vat and (k == "trung" or k == "trung vang") then
		vat = phim:FindFirstChild("TrungVang")
	end
	if not vat then
		for _, c in workspace:GetChildren() do
			tim(c:FindFirstChild("DoVat"))
		end
	end
	if not vat then
		warn("[PHIM] Không có đồ vật: " .. ten)
		return
	end
	if not viTriGocVat[vat :: Instance] then
		viTriGocVat[vat :: Instance] = if (vat :: Instance):IsA("BasePart") then (vat :: BasePart).CFrame else (vat :: Model):GetPivot()
	end
	theoDau[vat :: Instance] = a
	-- 2026-12-15: đồ vật bay sát trên đầu -> đèn của nó (vd PointLight trứng vàng) làm cháy sáng mặt: tắt khi đang cầm
	for _, l in (vat :: Instance):GetDescendants() do
		if l:IsA("Light") then
			(l :: Light).Enabled = false
		end
	end
	dien(a, "cheer")
	local chu = (vat :: Instance):GetAttribute("ChuBay") or if vat.Name == "TrungVang" then "★ TRỨNG VÀNG ★" else "★ " .. ten .. " ★"
	chuBay(a.head.Position + Vector3.new(0, 4, 0), chu, Color3.fromRGB(255, 215, 50), 340)
	task.wait(1)
end

---------------------------------------------------------------- bối cảnh, giờ, thời tiết
local anhSangGoc: { [string]: any }? = nil

local function datThoiTiet(gio: string?, troi: string?)
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local may = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not anhSangGoc then
		anhSangGoc = {
			ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient, Exposure = Lighting.ExposureCompensation,
			Density = atm and atm.Density, Haze = atm and atm.Haze, Cover = may and may.Cover,
		}
	end
	local g = anhSangGoc :: any
	Lighting.ClockTime = g.ClockTime
	Lighting.Brightness = g.Brightness
	Lighting.Ambient = g.Ambient
	Lighting.OutdoorAmbient = g.OutdoorAmbient
	Lighting.ExposureCompensation = g.Exposure
	if atm then
		atm.Density, atm.Haze = g.Density, g.Haze
	end
	if may then
		may.Cover = g.Cover
	end
	if mayMua then
		mayMua:Destroy()
		mayMua = nil
	end
	local kg = khongDau(gio or "")
	if kg:match("^sang") then
		Lighting.ClockTime = 9
	elseif kg:match("^trua") then
		Lighting.ClockTime = 12.5
	elseif kg:match("^chieu") or kg:match("hoang hon") then
		Lighting.ClockTime = 17.4
	elseif kg:match("^toi") or kg:match("^dem") then
		Lighting.ClockTime = 0
		Lighting.Brightness = 1
		Lighting.OutdoorAmbient = Color3.fromRGB(70, 80, 115)
		Lighting.Ambient = Color3.fromRGB(45, 50, 75)
	end
	local kt = khongDau(troi or "")
	local function hat(mau: Color3, toc: number, dai: number, so: number)
		if boiCanh:GetAttribute("TrongNha") then
			return
		end
		local p = Instance.new("Part")
		p.Name = "MayMua"
		p.Anchored, p.CanCollide, p.CanQuery, p.Transparency = true, false, false, 1
		p.Size = Vector3.new(90, 1, 90)
		local e = Instance.new("ParticleEmitter")
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Speed = NumberRange.new(toc)
		e.Lifetime = NumberRange.new(1.6)
		e.Rate = so
		e.Color = ColorSequence.new(mau)
		e.Size = NumberSequence.new(0.12)
		e.Squash = NumberSequence.new(dai)
		e.Transparency = NumberSequence.new(0.35)
		e.LightInfluence = 0.6
		e.Parent = p
		p.Parent = workspace
		mayMua = p
	end
	if kt:match("^may") or kt:match("^am u") then
		Lighting.Brightness = g.Brightness * 0.75
		if may then
			may.Cover = 0.85
		end
	elseif kt:match("^mua") or kt:match("^bao") then
		Lighting.Brightness = g.Brightness * 0.55
		Lighting.ExposureCompensation = g.Exposure - 0.2
		if may then
			may.Cover = 0.95
		end
		if atm then
			atm.Density = math.max(atm.Density, 0.38)
		end
		hat(Color3.fromRGB(200, 215, 235), 90, 3, 900)
	elseif kt:match("^suong") then
		if atm then
			atm.Density, atm.Haze = 0.55, 2.5
		end
	elseif kt:match("^tuyet") then
		Lighting.Brightness = g.Brightness * 0.85
		if may then
			may.Cover = 0.8
		end
		hat(Color3.new(1, 1, 1), 9, 0, 350)
	end
end

local function timBoiCanh(ten: string): Instance?
	local k = khongDau(ten)
	for _, c in workspace:GetChildren() do
		local tv = c:GetAttribute("BoiCanh")
		if tv and khongDau(tv) == k then
			return c
		end
	end
	return nil
end

local function vaoCanh(ten: string)
	local c = timBoiCanh(ten)
	if not c then
		warn("[PHIM] Chưa có bối cảnh: " .. ten .. " (nhờ Claude dựng trước)")
		return
	end
	boiCanh = c
	thamSoTia.FilterDescendantsInstances = { workspace:FindFirstChild("DienVien") :: Instance, mayMua :: any }
	table.clear(quatQuay)
	for _, m in c:GetDescendants() do
		if m:IsA("Model") and m:GetAttribute("Quay") then
			table.insert(quatQuay, m)
		end
	end
	-- đưa diễn viên tới chỗ đứng ban đầu của bối cảnh
	local xp = c:FindFirstChild("XuatPhat")
	if xp then
		local giua = c:FindFirstChild("Moc") and (c :: any).Moc:FindFirstChildWhichIsA("BasePart")
		local du = 0
		-- 2026-12-29: người không có chỗ ghi tên sẵn (map dựng tay ghi tên nhân vật cũ) thì nhận chỗ còn trống của map, từ
		-- hàng đầu ra sau. Trước đây lấy mốc đầu tiên tìm thấy (thứ tự ngẫu nhiên, có khi là cửa) -> đứng lơ lửng ngoài phòng
		local choThua: { BasePart } = {}
		for _, m in xp:GetChildren() do
			local chu = dienVien[khongDau(m.Name)]
			if m:IsA("BasePart") and not (chu and chu.coMat) then
				table.insert(choThua, m)
			end
		end
		table.sort(choThua, function(x, y)
			if math.abs(x.Position.Z - y.Position.Z) > 0.5 then
				return x.Position.Z < y.Position.Z
			end
			return x.Position.X < y.Position.X
		end)
		-- thứ tự cố định theo tên: quay liền cả phim hay quay từng cảnh đều đứng y chỗ cũ
		local thuTu = table.clone(danhSach)
		table.sort(thuTu, function(x, y)
			return x.ten < y.ten
		end)
		for _, a in thuTu do
			if not a.coMat then
				continue
			end
			local cho = xp:FindFirstChild(a.ten) :: BasePart?
			local cf: CFrame
			if cho then
				cf = cho.CFrame
			else
				du += 1
				if #choThua > 0 then
					cf = choThua[(du - 1) % #choThua + 1].CFrame -- hết chỗ thì đứng cạnh người trước (choTrong tìm ô trống)
				else
					local goc = if giua then giua.Position else c:GetPivot().Position
					cf = CFrame.new(goc + Vector3.new((du - 1) * 4 - 6, 0, 6))
				end
			end
			-- chỗ mặc định chật (người to chạm tay nhau) thì dịch sang chỗ trống theo bề ngang thân
			local cho0 = choTrong(a, cf.Position)
			cf = CFrame.new(cho0.X, datTai(cho0), cho0.Z) * (cf - cf.Position)
			local p = Vector3.new(cho0.X, cf.Position.Y + a.caoGoc, cho0.Z)
			local lv = phang(cf.LookVector)
			huyTruot(a)
			a.root.CFrame = CFrame.lookAt(p, p + (if lv.Magnitude > 0.01 then lv else Vector3.new(0, 0, 1)))
			a.trangThai = "dung"
			nen(a, "idle")
		end
	end
	local cd = canhCaiDat[khongDau(ten)] or {}
	datThoiTiet(cd.gio, cd.troi)
	-- xe của nhân vật (theo mô tả bối cảnh): ai "ngồi trên xe" thì lên xe ngay từ đầu cảnh
	if HanhDong.vaoCanh then
		local ok, e = pcall(HanhDong.vaoCanh, khongDau(ten))
		if not ok then
			warn("[PHIM] Lỗi xe khi vào cảnh: " .. tostring(e))
		end
	end
	if DienAnh.vaoCanh then
		pcall(DienAnh.vaoCanh)
	end
	snap = true
end

HanhDong.khoiTao({
	tween = tween, doi = doi, phang = phang, nen = nen, dien = dien, track = track, chuBay = chuBay, khoi = khoi,
	rung = rungCamera, timDiem = timDiem, chanCua = chanCua, choTrong = choTrong, quayVe = quayVe, diToi = diToi,
	diChuyen = diChuyen, KhuonMat = KhuonMat, dienVien = dienVien, danhSach = danhSach, giuCho = giuCho,
	roi = roi, dungDay = dungDay, khongDau = khongDau,
	boiCanh = function()
		return boiCanh
	end,
	fx = DienAnh,
})
if DienAnh.khoiTao then
	DienAnh.khoiTao({
		danhSach = danhSach, dienVien = dienVien, khongDau = khongDau, neVatCan = neVatCan, rung = rungCamera, hd = HanhDong,
		datCamTam = function(m)
			camTam = m
			snap = true
		end,
		camKhoa = function()
			return camKhoa or camRieng
		end,
		-- tiếng động đúng lúc (tool chèn khi dựng video)
		sfx = function(loai: string)
			if not SB then
				print(string.format("[SFX] %.2f | %s", os.clock() - T0, loai))
			end
		end,
		-- độ dài dự kiến của một nhóm lệnh: giọng đọc dài nhất (+0,4 giây như lúc nói) hoặc lệnh Chờ; chỉ hành động thì nil
		doDaiNhom = function(g: { any }): number?
			local t: number? = nil
			for _, l in g do
				if l.loai == "thoai" then
					local gi = thoiLuong[l.chiSo] or thoiLuong[tostring(l.chiSo)]
					local d = if gi then gi + 0.4 else math.clamp((utf8.len(l.noiDung) or #l.noiDung) * 0.065 + 1.1, 1.8, 9)
					t = math.max(t or 0, d)
				elseif l.loai == "cho" then
					t = math.max(t or 0, tonumber((l.noiDung:gsub(",", "."):match("[%d%.]+"))) or 1)
				end
			end
			return t
		end,
		-- đồ nhân vật đang cầm (đội trên đầu)
		doCam = function(a: any): Instance?
			for vat, x in theoDau do
				if x == a then
					return vat
				end
			end
			return nil
		end,
		quayVe = function(a: any, diem: Vector3, tg: number?)
			quayVe(a, diem, tg)
		end,
	})
end

-- dàn cảnh: "đứng ở" đặt tức thì khi màn đen (CUT) hoặc trước khi phim bắt đầu; cảnh nối tiếp thì đi bộ tới
local dangDen = false
local catNgay = false -- C7 cắt cụt: sáng lại tức thì, không mờ dần
local dangVut = false -- C4 vừa VỤT sang nơi khác: "đứng ở" đặt tức thì như CUT (không đi bộ), tới lệnh diễn đầu tiên thì thôi
local dangDanTruoc = false
local function laDanCanh(l: any): boolean
	if l.loai ~= "hanhdong" then
		return false
	end
	local k = khongDau(l.noiDung)
	return k:match("^dung o ") ~= nil or k:match("^vao vi tri ") ~= nil or k:match("^vang mat") ~= nil
end
-- ẩn / hiện tức thì, không hiệu ứng (dàn cảnh): người vắng mặt không tính vào khung toàn cảnh
function anNgay(a: DienVien, hien: boolean)
	if DienAnh.hienNguoi then
		DienAnh.hienNguoi(a) -- đang ẩn vì cú máy: trả lại trước, khỏi lẫn hai kiểu ẩn
	end
	for _, p in a.model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			p.LocalTransparencyModifier = if hien then 0 else 1
		elseif p:IsA("Decal") or p:IsA("Texture") then
			-- 2026-12-24: mặt (Decal "Mat") ẩn/hiện cùng thân, không còn mặt lơ lửng khi người vắng mặt
			p.LocalTransparencyModifier = if hien then 0 else 1
		elseif (p:IsA("SurfaceGui") or p:IsA("BillboardGui")) and p.Name ~= "BongThoai" then
			p.Enabled = hien
		end
	end
	(a :: any)._an = not hien
	a.coMat = hien
end
-- "Tên > biến thành <Tên mẫu khác>": cùng một nhân vật đổi sang mẫu khác ngay tại chỗ (khói, người cũ ẩn, người mới đứng đúng chỗ đó)
local function bienThanh(a: DienVien, b: DienVien)
	local cho = chanCua(a)
	local xoay = a.root.CFrame - a.root.Position
	if a.trangThai == "nam" or a.trangThai == "leo" then
		xoay = CFrame.new()
	end
	huyTruot(b)
	b.root.CFrame = CFrame.new(cho + Vector3.new(0, b.caoGoc, 0)) * xoay
	b.trangThai = if cho.Y >= DINH_Y - 0.5 then "tren" else "dung"
	anNgay(a, false)
	anNgay(b, true)
	pcall(KhuonMat.kinh, b.model, a.model:GetAttribute("PH_BoKinh") ~= true) -- cùng một người: đang bỏ kính thì mẫu mới cũng bỏ kính
	nen(b, "idle")
	if SB or dangDanTruoc then
		return
	end
	if DienAnh.hienNguoi then
		DienAnh.hienNguoi(b, 2.5) -- máy đang quay người cũ: đừng ẩn mẫu mới vì tưởng là người đứng chắn
	end
	khoi(b.root.Position)
	khoi(cho)
	chuBay(b.head.Position + Vector3.new(0, 1.5, 0), "BÙM!", Color3.fromRGB(255, 210, 60), 170)
	task.wait(0.45)
end
-- mẫu chỉ xuất hiện nhờ "biến thành": ẩn tới lúc đó (không đứng sẵn cạnh chính mình)
local function anMauChoBien(truoc: { Lenh }, ds: { Lenh })
	local daGap: { [any]: boolean } = {}
	for _, bang in { truoc, ds } do
		for _, l in bang do
			if l.ai then
				daGap[l.ai] = true
				local r = if l.loai == "hanhdong" then khongDau(l.noiDung):match("^bien thanh (.+)$") else nil
				local b = if r then dienVien[r] else nil
				if b and not daGap[b] then
					daGap[b] = true
					anNgay(b, false)
				end
			end
		end
	end
end
-- chỗ trống gần điểm: nhiều người cùng đứng một nơi thì xếp hàng ngang (trục X, máy toàn cảnh nhìn theo -Z)
local function oTrong(a: DienVien, diem: Vector3, huong: Vector3?): Vector3
	-- huong: chỉ xếp về một phía (ví dụ phía sau vạch xuất phát); không có thì xếp hai bên theo trục X
	local ngang = if huong and huong.Magnitude > 0.01 then phang(huong).Unit else Vector3.new(1, 0, 0)
	local motPhia = huong ~= nil and huong.Magnitude > 0.01
	local sau = Vector3.new(0, 0, 1)
	if motPhia and math.abs(ngang.Z) > 0.7 then
		sau = Vector3.new(-1, 0, 0)
	end
	local tiaXep = RaycastParams.new()
	tiaXep.FilterType = Enum.RaycastFilterType.Include
	tiaXep.FilterDescendantsInstances = { boiCanh }
	local function ranh(p: Vector3): boolean
		for _, b in danhSach do
			if b ~= a and b.coMat and phang(chanCua(b) - p).Magnitude < khoangCan(a, b) then
				return false
			end
		end
		-- không xếp xuyên qua tường / vật ra phía bên kia (hàng gặp tường thì sang hàng sau)
		local tu = diem + Vector3.new(0, 3, 0)
		local toi = p + Vector3.new(0, 3, 0) - tu
		if toi.Magnitude > 0.1 then
			local kq = workspace:Raycast(tu, toi + toi.Unit * nuaRong(a), tiaXep)
			if kq and kq.Instance.Transparency < 0.9 then
				return false
			end
		end
		return coDat(p, diem.Y) and not biVatChan(a, p)
	end
	for hang = 0, 2 do
		for buoc = 0, 60 do
			local d = buoc * 0.5
			for _, ben in (if motPhia or d == 0 then { 1 } else { 1, -1 }) do
				local p = diem + ngang * (d * ben) + sau * (hang * (5 + nuaRong(a) * 1.6))
				if ranh(p) then
					return p
				end
			end
		end
	end
	return diem
end
-- "bỏ kính" -> false, "đeo kính" -> true, lệnh khác -> nil
local function lenhKinh(k: string): boolean?
	if k:match("^bo kinh") or k:match("^thao kinh") or k:match("^go kinh") then
		return false
	end
	return if k:match("^deo kinh") or k:match("^deo lai kinh") then true else nil
end
local function thucHien0(a: DienVien, goc: string)
	local k = khongDau(goc)
	local deo = lenhKinh(k)
	if deo ~= nil and (SB or dangDanTruoc) then -- dàn sẵn / chụp bảng phân cảnh: đổi ngay, không diễn
		pcall(KhuonMat.kinh, a.model, deo)
		return
	end
	if HanhDong.lam(a, k, goc) then
		return
	end
	local r, r2
	r = k:match("^chay toi (.+)$") or k:match("^chay den (.+)$") or k:match("^chay ve (.+)$")
	if r then
		return diToi(a, r, 17, "run")
	end
	r = k:match("^di toi (.+)$") or k:match("^di den (.+)$") or k:match("^di ve (.+)$")
	if r then
		return diToi(a, r, 7, "walk")
	end
	if k:match("^leo len dinh") or k:match("^leo toi dinh") then
		return leoDinh(a)
	end
	r = k:match("^leo len (%d+)") or k:match("^leo (%d+)")
	if r then
		local n = tonumber(r) :: number
		if n >= DINH_Y - 3 then
			return leoDinh(a)
		end
		return leoToi(a, n)
	end
	if k:match("^leo") then
		local hien = if a.trangThai == "leo" then a.root.Position.Y - a.caoGoc else 0
		return leoToi(a, math.min(hien + 12, DINH_Y - 4))
	end
	if k:match("^roi") or k:match("^nga") or k:match("^te") then
		return roi(a)
	end
	if k:match("^dung day") or k:match("^dung len") then
		return dungDay(a)
	end
	r = k:match("^tat (.+)$") or k:match("^danh (.+)$") or k:match("^dam (.+)$")
	if r then
		local _, b = timDiem(a, r)
		if b then
			return tat(a, b)
		end
		return
	end
	r, r2 = k:match("^nem (.-) vao (.+)$")
	if r then
		local _, b = timDiem(a, r2)
		if b then
			return nem(a, r, b)
		end
		return
	end
	-- đặt vị trí đầu cảnh (dàn cảnh): đặt thẳng, không khói, không chờ
	if k:match("^vang mat") then
		anNgay(a, false)
		return
	end
	r = k:match("^dung o (.+)$") or k:match("^vao vi tri (.+)$")
	if r then
		local diem, nguoi = timDiem(a, r)
		if not diem or nguoi == a then
			return
		end
		if (a :: any)._an then
			anNgay(a, true)
		end
		if nguoi then
			diem += Vector3.new(4, 0, 0)
		end
		local hx = mocVuaTim and mocVuaTim:GetAttribute("HuongXep")
		local p = oTrong(a, diem, if typeof(hx) == "Vector3" then hx else nil)
		p = Vector3.new(p.X, datTai(p), p.Z)
		if dangDen or dangDanTruoc or dangVut then
			local xoay = a.root.CFrame - a.root.Position
			if a.trangThai == "nam" or a.trangThai == "leo" then
				xoay = CFrame.new()
			end
			huyTruot(a)
			a.root.CFrame = CFrame.new(p + Vector3.new(0, a.caoGoc, 0)) * xoay
			a.trangThai = if p.Y >= DINH_Y - 0.5 then "tren" else "dung"
			nen(a, "idle")
		elseif phang(chanCua(a) - p).Magnitude > 3 then
			-- cảnh nối tiếp: không nhảy chỗ trước mắt người xem, đi bộ tới
			return diToi(a, r, 7, "walk")
		end
		return
	end
	r = k:match("^bien thanh (.+)$")
	if r then
		local b = dienVien[r]
		if b and b ~= a then
			bienThanh(a, b)
		end
		return
	end
	r = k:match("^dich chuyen toi (.+)$") or k:match("^dich chuyen den (.+)$") or k:match("^bien toi (.+)$")
	if r then
		return dichChuyen(a, r)
	end
	if k:match("^vay tay") then
		dien(a, "wave", 1, true)
		return
	end
	if k:match("^chi tay") then
		dien(a, "point", 1, true)
		return
	end
	if k:match("^co vu") or k:match("^reo ho") then
		dien(a, "cheer", 1, true)
		return
	end
	if k:match("^cuoi lon") or k:match("^cuoi to") then
		KhuonMat.dat(a.head, "cuoi")
		a.head:SetAttribute("MatLenhLuc", os.clock())
		task.spawn(function()
			for i = 1, 3 do
				chuBay(a.head.Position + Vector3.new(math.random(-20, 20) / 10, 1 + i * 0.6, 0), "HA HA", Color3.fromRGB(230, 30, 30), 160)
				task.wait(0.35)
			end
		end)
		dien(a, "laugh", 1, true)
		return
	end
	if k:match("^nhay mua") or k:match("^nhay nhot") then
		nen(a, "dance")
		return
	end
	if k:match("^nhay") then
		local cf = a.root.CFrame
		dien(a, "jump")
		doi(tween(a.root, { CFrame = cf + Vector3.new(0, 3, 0) }, 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
		doi(tween(a.root, { CFrame = cf }, 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
		return
	end
	r = k:match("^mat (.+)$") or k:match("^bieu cam (.+)$")
	if r then
		KhuonMat.dat(a.head, camXuc(r) or "binhthuong")
		a.head:SetAttribute("MatLenhLuc", os.clock()) -- kịch bản ra lệnh mặt riêng: phản ứng nghe không đè
		task.wait(0.3)
		return
	end
	r = k:match("^nhin (.+)$") or k:match("^quay ve (.+)$")
	if r then
		local diem, b = timDiem(a, r)
		if diem then
			quayVe(a, if b then b.root.Position else diem)
		end
		return
	end
	r = k:match("^cam (.+)$") or k:match("^lay (.+)$") or k:match("^nhat (.+)$")
	if r then
		return camDo(a, r)
	end
	-- ===== tư thế mới =====
	r = k:match("^ron ren toi (.+)$") or k:match("^ron ren den (.+)$")
	if r then
		return diToi(a, r, 4, "ronren")
	end
	if k:match("^khoanh tay") then
		nen(a, "khoanhtay")
		task.wait(0.6)
		return
	end
	if k:match("^chong nanh") then
		nen(a, "chongnanh")
		task.wait(0.6)
		return
	end
	if k:match("^om mat") then
		nen(a, "omat")
		task.wait(1.2)
		return
	end
	if k:match("^run so") or k:match("^run ray") or k:match("^lui lai") then
		nen(a, "runso")
		task.wait(1.2)
		return
	end
	if k:match("^nhun vai") or k:match("^xoe tay") then
		dien(a, "nhunvai", 1, true)
		return
	end
	if k:match("^gio nam dam") or k:match("^gio dam") or k:match("^gian du") then
		dien(a, "giudam", 1, true)
		return
	end
	if k:match("^an mung") then
		dien(a, "ammung", 1, true)
		return
	end
	if k:match("^che gieu") or k:match("^chi cuoi") then
		task.spawn(function()
			for i = 1, 3 do
				chuBay(a.head.Position + Vector3.new(math.random(-20, 20) / 10, 1 + i * 0.6, 0), "HA HA", Color3.fromRGB(230, 30, 30), 160)
				task.wait(0.35)
			end
		end)
		dien(a, "chegieu", 1, true)
		return
	end
	if k:match("^gai dau") then
		dien(a, "gaidau", 1, true)
		return
	end
	if k:match("^dung yen") or k:match("^dung thang") then
		nen(a, "idle")
		return
	end
	warn("[PHIM] Không hiểu hành động của " .. a.ten .. ": " .. goc)
end
local function thucHien(a: DienVien, goc: string)
	local da = a :: any
	da._ddLam = (da._ddLam or 0) + 1
	local ok, e = pcall(thucHien0, a, goc)
	da._ddLam -= 1
	da._nghiLuc = os.clock()
	if not ok then
		error(e, 0)
	end
end

---------------------------------------------------------------- đọc kịch bản
type Lenh = { loai: string, ai: DienVien?, noiDung: string, cx: string?, cungLuc: boolean, dong: number, chiSo: number? }

local canhDau: string? = nil -- bối cảnh đầu tiên khai báo trong kịch bản
local function phanTich(vanBan: string): { Lenh }
	local ds: { Lenh } = {}
	local canhDangDoc: string? = nil
	local soDong = 0
	local soThoai = 0
	for dong in (vanBan .. "\n"):gmatch("(.-)\r?\n") do
		soDong += 1
		local s = trim(dong)
		if s:sub(1, 1) == "#" then
			-- ghi chú, nhưng đọc khối mô tả bối cảnh và lệnh chuyển bối cảnh
			local kd = khongDau(s)
			local ten = kd:match("^#%s*%[boi canh%]%s*(.-)%s*$")
			if ten then
				canhDangDoc = ten
				canhCaiDat[ten] = canhCaiDat[ten] or {}
				if not canhDau then
					canhDau = ten
				end
			elseif canhDangDoc and kd:match("^#%s*thoi gian%s*:") then
				canhCaiDat[canhDangDoc].gio = trim((kd:match(":%s*(.*)$") or ""):gsub("%(.*", ""))
			elseif canhDangDoc and kd:match("^#%s*thoi tiet%s*:") then
				canhCaiDat[canhDangDoc].troi = trim((kd:match(":%s*(.*)$") or ""):gsub("%(.*", ""))
			else
				local sang = kd:match("^#%s*>>>%s*chuyen boi canh%s*:%s*(.-)%s*$") or kd:match("^#%s*boi canh%s*:%s*(.-)%s*$")
				local cc = kd:match("^#%s*chuyen canh%s*:%s*(.-)%s*$")
				-- dựng phim (2026-12-24): "# Hiệu ứng: quay chậm 2 / zoom mặt Nam", "# [ĐỒ HỌA] giới thiệu: Nam | ..."
				-- "# [ĐỒ HỌA] thẻ: 3 GIỜ SAU...", "# [ĐỒ HỌA] chia đôi: Khoa | Nam" (giữ nguyên chữ có dấu để hiện lên hình)
				local hu = kd:match("^#%s*hieu ung%s*:%s*(.-)%s*$")
				local dh = kd:match("^#%s*%[%s*do hoa%s*%]%s*(.-)%s*$")
				local thoGoc = trim((s:match("^[^:]*:(.*)$") or ""))
				if dh then
					local khoaDh = trim(dh:match("^([^:]*)") or "")
					if khoaDh == "gioi thieu" or khoaDh == "the" or khoaDh == "chia doi" then
						table.insert(ds, { loai = "hieuung", noiDung = khoaDh .. ": " .. thoGoc, cungLuc = false, dong = soDong })
					end
				end
				if hu then
					table.insert(ds, { loai = "hieuung", noiDung = hu, cungLuc = false, dong = soDong })
				elseif sang then
					table.insert(ds, { loai = "boicanh", noiDung = sang, cungLuc = false, dong = soDong })
				elseif cc then
					table.insert(ds, { loai = "chuyencanh", noiDung = cc, cungLuc = false, dong = soDong })
				end
			end
			continue
		end
		if s == "" or s:sub(1, 2) == "--" then
			continue
		end
		local cungLuc = false
		if s:sub(1, 1) == "+" then
			cungLuc = true
			s = trim(s:sub(2))
		end
		local ai, hanhDong = s:match("^([^:>]-)%s*>%s*(.+)$")
		if ai and hanhDong then
			local a = dienVien[khongDau(ai)]
			if a then
				table.insert(ds, { loai = "hanhdong", ai = a, noiDung = hanhDong, cungLuc = cungLuc, dong = soDong })
			else
				warn("[PHIM] Dòng " .. soDong .. ": không có nhân vật '" .. ai .. "'")
			end
			continue
		end
		local khoa, giaTri = s:match("^([^:]-)%s*:%s*(.*)$")
		if not khoa then
			warn("[PHIM] Dòng " .. soDong .. ": không hiểu '" .. s .. "'")
			continue
		end
		local kk = khongDau(khoa)
		if kk == "canh" or kk == "tieu de" then
			table.insert(ds, { loai = "tieude", noiDung = giaTri, cungLuc = cungLuc, dong = soDong })
		elseif kk == "camera" or kk == "may quay" then
			table.insert(ds, { loai = "camera", noiDung = giaTri, cungLuc = cungLuc, dong = soDong })
		elseif kk == "cho" or kk == "doi" then
			table.insert(ds, { loai = "cho", noiDung = giaTri, cungLuc = cungLuc, dong = soDong })
		else
			local a = dienVien[kk]
			if a then
				local cx, loi = giaTri:match("^%((.-)%)%s*(.*)$")
				soThoai += 1
				table.insert(ds, { loai = "thoai", ai = a, noiDung = loi or giaTri, cx = camXuc(cx), cungLuc = cungLuc, dong = soDong, chiSo = soThoai })
			else
				warn("[PHIM] Dòng " .. soDong .. ": không có nhân vật '" .. khoa .. "'")
			end
		end
	end
	return ds
end

-- "góc riêng max (xoay 35, doc 12, xa 9, ong 50, tam 0 1.5 0)" | "góc riêng (dat x y z, nhin x y z, ong 50)"
local function docGocRieng(k: string): CheDo?
	local ten, ts = k:match("^goc rieng%s*([^%(]-)%s*%((.*)%)%s*$")
	if not ts then
		return nil
	end
	local SO = "(%-?[%d%.]+)"
	local function so1(khoa: string): number?
		local v = ts:match(khoa .. "%s+" .. SO)
		return if v then tonumber(v) else nil
	end
	local function so3(khoa: string): Vector3?
		local a, b, c = ts:match(khoa .. "%s+" .. SO .. "%s+" .. SO .. "%s+" .. SO)
		if a and tonumber(a) and tonumber(b) and tonumber(c) then
			return Vector3.new(tonumber(a) :: number, tonumber(b) :: number, tonumber(c) :: number)
		end
		return nil
	end
	local m: any = { kieu = "rieng", ong = math.clamp(so1("ong") or 60, 5, 120) }
	if ten ~= "" then
		m.a = dienVien[ten]
		if not m.a then
			return nil
		end
		m.xoay = so1("xoay") or 0
		m.doc = math.clamp(so1("doc") or 0, -89, 89)
		m.xa = math.clamp(so1("xa") or 10, 0.5, 400)
		m.tam = so3("tam") or Vector3.new(0, 1.5, 0)
	else
		m.dat, m.nhin = so3("dat"), so3("nhin")
		if not (m.dat and m.nhin) or (m.dat - m.nhin).Magnitude < 0.01 then
			return nil
		end
	end
	return m
end

local CAM_PHU_DAU = { "rung", "nhip", "khoa", "tu dong", "mo khoa", "dao dien", "tat dao dien", "bat dao dien" }
local function lenhCamera(s: string)
	local k = khongDau(s)
	if k:match("^goc rieng") then
		local m = docGocRieng(k)
		if not m then
			warn("[PHIM] Góc riêng viết chưa đúng: " .. s)
			return
		end
		camRieng = true
		camTam = nil
		return datCam(m :: CheDo)
	end
	-- lệnh máy quay mở shot khác: thôi giữ góc riêng của shot trước
	local phu = false
	for _, p in CAM_PHU_DAU do
		if k:sub(1, #p) == p then
			phu = true
			break
		end
	end
	if not phu or k:match("^tu dong") or k:match("^mo khoa") then
		camRieng = false
	end
	if DienAnh.lenhCamera then
		local ok, xong = pcall(DienAnh.lenhCamera, k)
		if ok and xong then
			return
		end
	end
	local r = k:match("^can (.+)$") or k:match("^can canh (.+)$")
	if r and dienVien[r] then
		return datCam({ kieu = "can", a = dienVien[r] })
	end
	r = k:match("^theo (.+)$")
	if r and dienVien[r] then
		return datCam({ kieu = "theo", a = dienVien[r] })
	end
	if k:match("tuong") then
		return datCam({ kieu = "tuong" })
	end
	if k:match("^toan") then
		return datCam({ kieu = "toan" })
	end
	if k:match("^rung") then
		return rungCamera(0.5, 1.2)
	end
	if k:match("^khoa") then
		camKhoa = true
		return
	end
	if k:match("^tu dong") or k:match("^mo khoa") then
		camKhoa = false
		return
	end
	warn("[PHIM] Không hiểu lệnh camera: " .. s)
end

local CAM_PHU = { "rung", "nhip", "khoa", "tu dong", "mo khoa", "dao dien", "tat dao dien", "bat dao dien" }
-- lệnh Camera mở một shot mới (không phải lệnh phụ như rung, khoá...)
local function laShot(l: any): boolean
	if l.loai ~= "camera" then
		return false
	end
	local k = khongDau(l.noiDung)
	for _, p in CAM_PHU do
		if k:sub(1, #p) == p then
			return false
		end
	end
	return true
end

-- hiệu ứng âm thanh: in mốc ra log, tool dựng video chèn tiếng vù/bùm/boing... đúng lúc
local SFX_HD = {
	{ "^nhay", "boing" }, { "^bat len", "boing" }, { "^roi", "bich" }, { "^nga", "bich" }, { "^te", "bich" },
	{ "^dam", "bop" }, { "^tat", "bop" }, { "^danh", "bop" }, { "^dap", "bop" }, { "^da ", "bop" },
	{ "^chay", "vu" }, { "^nem", "vu" }, { "^lon", "vu" }, { "^xoay", "vu" }, { "^phong", "vu" },
	{ "^dich chuyen", "pop" }, { "^bien", "pop" }, { "^hien ra", "pop" },
}
local SFX_CX = { soc = "dundun", ngacnhien = "dundun", choang = "dundun", khoc = "buon", khocoa = "buon", buon = "buon" }
local function sfx(loai: string)
	if not SB then
		print(string.format("[SFX] %.2f | %s", os.clock() - T0, loai))
	end
end
local function sfxLenh(l: Lenh)
	if l.loai == "hanhdong" and not laDanCanh(l) then
		local k = khongDau(l.noiDung)
		for _, m in SFX_HD do
			if k:match(m[1]) then
				return sfx(m[2])
			end
		end
	elseif l.loai == "thoai" and l.cx then
		local c = camXuc(l.cx)
		if c and SFX_CX[c] then
			sfx(SFX_CX[c])
		end
	elseif l.loai == "tieude" then
		sfx("tieude")
	elseif l.loai == "chuyencanh" and khongDau(l.noiDung):match("^cut") then
		sfx("vu")
	elseif l.loai == "chuyencanh" then
		local k = khongDau(l.noiDung)
		if k:match("^vut") then
			sfx("vu")
		elseif k:match("^cat cut") or k:match("^cat phut") then
			sfx("tung")
		elseif k:match("hoi tuong") then
			sfx("vuvu")
		end
	elseif l.loai == "hieuung" then
		local k = khongDau(l.noiDung)
		if k:match("^gioi thieu") then
			sfx("cach")
		elseif k:match("^the") then
			sfx("tictac")
		elseif k:match("^quay cham") or k:match("^cham lai") then
			sfx("chamlai")
		end
	elseif l.loai == "camera" and khongDau(l.noiDung):match("^rung") then
		sfx("bum")
	end
end

-- hiệu ứng dựng phim (2026-12-24, user duyệt C1 C2 C8 C9 C10): chạy trong máy, máy quay ghi lại luôn
local function hieuUng(l: Lenh)
	if SB then
		return -- storyboard chỉ dàn cảnh
	end
	local k = khongDau(l.noiDung)
	local giaTri = trim(l.noiDung:match("^[^:]*:(.*)$") or "")
	if k:match("^gioi thieu") then
		local ten, phu = giaTri:match("^(.-)%s*|%s*(.*)$")
		ten = trim(ten or giaTri)
		local a = dienVien[khongDau(ten)]
		if a and DienAnh.gioiThieu then
			DienAnh.gioiThieu(a, a.ten or ten, phu)
		else
			warn("[PHIM] Giới thiệu: không có nhân vật '" .. ten .. "'")
		end
	elseif k:match("^the") then
		local chu, giay = giaTri:match("^(.-)%s+(%d+[%.,]?%d*)%s*$")
		local g = if giay then tonumber((giay:gsub(",", "."))) else nil
		if not (chu and g and g <= 6 and chu ~= "") then
			chu, g = giaTri, nil
		end
		if DienAnh.the and chu ~= "" then
			DienAnh.the(chu, g)
		end
	elseif k:match("^chia doi") then
		local v = khongDau(giaTri)
		if v == "" or v:match("^tat") or v:match("^het") or v:match("^off") then
			if DienAnh.chiaDoiTat then
				DienAnh.chiaDoiTat()
			end
		else
			local x, y = v:match("^(.-)%s*|%s*(.-)$")
			local a, b = dienVien[trim(x or "")], dienVien[trim(y or "")]
			if a and b and DienAnh.chiaDoi then
				DienAnh.chiaDoi(a, b)
			else
				warn("[PHIM] Chia đôi: cần 2 nhân vật, vd 'chia đôi: Khoa | Nam'")
			end
		end
	elseif k:match("^quay cham") or k:match("^cham lai") then
		-- quay chậm làm ở bước dựng video (kéo dài đoạn hình, dời tiếng theo): in mốc cho tool
		local giay = tonumber(k:match("([%d%.]+)") or "2") or 2
		print(string.format("[HIEU] %.2f | quaycham | %.2f", os.clock() - T0, math.clamp(giay, 0.5, 5)))
	elseif k:match("^zoom mat") or k:match("^zoom phan ung") then
		local ten = trim((k:gsub("^zoom mat", ""):gsub("^zoom phan ung", "")))
		if DienAnh.lenhCamera then
			pcall(DienAnh.lenhCamera, "zoom mat " .. ten)
		end
	end
end

local function chayLenh(l: Lenh)
	pcall(sfxLenh, l)
	if SB and (l.loai == "thoai" or l.loai == "tieude" or l.loai == "cho" or (l.loai == "hanhdong" and not laDanCanh(l))) then
		sbDongCuoi = l.dong
	end
	if l.loai == "thoai" and l.ai then
		noi(l.ai, l.cx, l.noiDung, l.chiSo or 0)
	elseif l.loai == "hanhdong" and l.ai then
		thucHien(l.ai, l.noiDung)
	elseif l.loai == "camera" then
		if not (DienAnh.daXuLy and DienAnh.daXuLy(l)) then
			lenhCamera(l.noiDung)
		end
	elseif l.loai == "cho" then
		local g = tonumber((l.noiDung:gsub(",", "."):match("[%d%.]+"))) or 1
		task.wait(if SB then math.min(g, 0.3) else g)
	elseif l.loai == "tieude" then
		tieuDe(l.noiDung)
	elseif l.loai == "boicanh" then
		-- cảnh mới vẫn ở bối cảnh đang quay thì diễn tiếp, không đưa diễn viên về chỗ cũ
		if boiCanh and timBoiCanh(l.noiDung) == boiCanh then
			return
		end
		traDoVat() -- sang bối cảnh khác: đồ đang cầm về chỗ cũ
		-- chuyển bối cảnh = CUT: tắt đen, đổi bối cảnh; giữ đen cho tới khi dàn cảnh xong (vòng chạy sẽ sáng lại)
		if not dangDen then
			local den = manHinh:FindFirstChild("Den") :: Frame
			doi(tween(den, { BackgroundTransparency = 0.02 }, 0.35))
		end
		vaoCanh(l.noiDung)
		dangDen = true
		task.wait(0.25)
	elseif l.loai == "hieuung" then
		hieuUng(l)
	elseif l.loai == "chuyencanh" then
		local kcc = khongDau(l.noiDung)
		-- C4 vụt: máy quét ngang nhòe sang cảnh sau (không màn đen)
		if kcc:match("^vut") then
			if not SB and DienAnh.vut then
				traDoVat()
				DienAnh.vut()
				dangVut = true
			end
			return
		end
		-- C7 cắt cụt: tắt phụt (không mờ dần), im 0,12 giây rồi hiện cảnh sau ngay
		if kcc:match("^cat cut") or kcc:match("^cat phut") then
			traDoVat()
			if not dangDen then
				local den = manHinh:FindFirstChild("Den") :: Frame
				den.BackgroundTransparency = 0
				dangDen = true
				catNgay = true
				snap = true
				task.wait(if SB then 0.05 else 0.12)
			end
			return
		end
		-- C11 hồi tưởng: vào / ra (tool thêm tiếng vọng cho thoại trong đoạn này)
		if kcc:match("hoi tuong") then
			local bat = not (kcc:match("^het") or kcc:match("^ket thuc") or kcc:match("^thoat") or kcc:match("^ra "))
			if not SB then
				print(string.format("[HIEU] %.2f | hoituong | %d", os.clock() - T0, if bat then 1 else 0))
			end
			if DienAnh.hoiTuong and not SB then
				DienAnh.hoiTuong(bat)
			end
			return
		end
		-- "# Chuyển cảnh: CUT" trong cùng bối cảnh: cắt đen sang phân cảnh khác; "nối tiếp" thì diễn tiếp
		if khongDau(l.noiDung):match("^cut") then
			traDoVat() -- CUT: đồ đang cầm về chỗ cũ
		end
		if khongDau(l.noiDung):match("^cut") and not dangDen then
			local den = manHinh:FindFirstChild("Den") :: Frame
			doi(tween(den, { BackgroundTransparency = 0.02 }, 0.35))
			dangDen = true
			snap = true
			task.wait(0.25)
		end
	end
end

-- chọn góc máy cho một nhóm lệnh (dùng chung cho lúc quay và lúc dàn storyboard -> hai bên ra cùng góc)
local function chonGocNhom(g: { Lenh })
	-- tự cắt cận mặt người đang nói
	local nguoiNoi: DienVien? = nil
	for _, l in g do
		if l.loai == "thoai" then
			nguoiNoi = l.ai
			break
		end
	end
	local daChon = false
	if camRieng and not camKhoa and camCoSo.kieu == "rieng" and DienAnh.riengConDung then
		local lienQuan = {}
		for _, l in g do
			if l.ai and (l.loai == "thoai" or (l.loai == "hanhdong" and not laDanCanh(l))) then
				table.insert(lienQuan, l.ai)
			end
		end
		if not DienAnh.riengConDung(tinhCam(camCoSo), (camCoSo :: any).ong, lienQuan) then
			-- góc riêng không thấy ai đang diễn (khung trống / việc chính ở chỗ khác): trả máy cho đạo diễn
			print("[GOC RIENG] khong thay nguoi dang dien -> dao dien chon goc")
			camRieng = false
		end
	end
	if DienAnh.nhom then
		local ok, kq = pcall(DienAnh.nhom, g)
		if ok then
			daChon = kq == true
		else
			warn("[PHIM] Lỗi đạo diễn hình ảnh: " .. tostring(kq))
		end
	end
	if daChon then
		-- đạo diễn hình ảnh đã chọn góc máy
	elseif camRieng then
		-- góc riêng người dùng tự đặt: GIỮ khi có người nói (trước đây bị kiểu "cận" cũ thay mất, dính vai / tóc người khác)
		if camTam then
			camTam = nil
			snap = true
		end
	elseif nguoiNoi and not camKhoa then
		if not (camTam and camTam.a == nguoiNoi) then
			camTam = { kieu = "can", a = nguoiNoi }
			snap = true
		end
	elseif camTam then
		camTam = nil
		snap = true
	end
end

-- place mới tạo: Roblox tự sinh nhân vật người chơi, đứng lọt vào cảnh quay và chắn đường -> gỡ khỏi máy quay
local function anNguoiChoi()
	local toi = Players.LocalPlayer
	if not toi then
		return
	end
	local function go(c: Model)
		task.defer(function()
			pcall(function()
				c.Parent = nil
			end)
		end)
	end
	if toi.Character then
		go(toi.Character)
	end
	toi.CharacterAdded:Connect(go)
end
-- place mới tạo bật StreamingEnabled: map dựng ở xa chưa tải tới máy quay -> phim quay nhầm trên sân vách đá
local function choMapTai(ds: { Lenh })
	if not workspace.StreamingEnabled then
		return
	end
	local can: { [string]: boolean } = {}
	if canhDau then
		can[canhDau] = true
	end
	for _, l in ds do
		if l.loai == "boicanh" then
			can[l.noiDung] = true
		end
	end
	for ten in can do
		local han = os.clock() + 20
		local du = false
		while not du and os.clock() < han do
			local c = timBoiCanh(ten)
			local m = c and c:FindFirstChild("Moc")
			du = m ~= nil and m:FindFirstChildWhichIsA("BasePart") ~= nil
			if not du then
				if c and c:IsA("Model") then
					pcall(function()
						Players.LocalPlayer:RequestStreamAroundAsync(c:GetPivot().Position, 5)
					end)
				end
				task.wait(0.2)
			end
		end
		if not du then
			warn("[PHIM] Map chưa tải xong: " .. ten)
		end
	end
end

function D.chay(vanBan: string, tl: { [any]: number }?)
	anNguoiChoi()
	-- tool yêu cầu chụp ảnh chân dung nhân vật: chạy chế độ chụp thay cho phim
	local dsChup = workspace:GetAttribute("PhimHuyen_ChupAnh")
	if type(dsChup) == "string" and dsChup ~= "" then
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
		end)
		local ms = Goc:FindFirstChild("ChupAnh")
		local ok, e = pcall(function()
			(require(ms :: ModuleScript) :: any).chay(string.split(dsChup, "|"))
		end)
		if not ok then
			warn("[PHIM] Lỗi chụp ảnh: " .. tostring(e))
			Goc:SetAttribute("ChupAnh_Het", true)
		end
		return
	end
	thoiLuong = tl or {}
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	end)
	-- ẩn nút logo/menu Roblox và con trỏ chuột để khung phim sạch
	for _ = 1, 10 do
		if pcall(function()
			StarterGui:SetCore("TopbarEnabled", false)
		end) then
			break
		end
		task.wait(0.2)
	end
	game:GetService("UserInputService").MouseIconEnabled = false
	napDienVien()
	-- mô hình 3D từ file .obj (nếu nhân vật có): dựng lưới, gắn vào diễn viên
	do
		local ms = Goc:FindFirstChild("MoHinh3D")
		if ms then
			local ok, e = pcall(function()
				return (require(ms) :: any).apDung(workspace:FindFirstChild("DienVien"))
			end)
			if not ok then
				warn("[PHIM] Lỗi MoHinh3D: " .. tostring(e))
			end
		end
	end
	taoManHinh()
	if DienAnh.batDau then
		local ok, e = pcall(DienAnh.batDau)
		if not ok then
			warn("[PHIM] Lỗi DienAnh: " .. tostring(e))
		end
	end
	for _, a in danhSach do
		nen(a, "idle")
	end
	local ds = phanTich(vanBan)
	choMapTai(ds)
	-- QUAY TỪNG CẢNH / TỪNG SHOT: tool (qua plugin) đặt workspace.PhimHuyen_ChiDong = "a-b" -> chỉ diễn các dòng
	-- a..b-1. Dạng "a-b@c" (quay một shot giữa cảnh): các dòng c..a-1 của cảnh được DÀN SẴN trong màn đen (chỗ đứng,
	-- vắng mặt, biểu cảm, hướng nhìn, đi/chạy tới đích) để shot mở ra đúng như lúc quay liền cả cảnh.
	-- Bối cảnh mở đầu = bối cảnh đang dùng tại dòng a (lệnh chuyển bối cảnh cuối cùng phía trên), số câu thoại
	-- giữ nguyên như cả phim để tool khớp đúng file giọng đọc.
	local danSan: { Lenh } = {}
	do
		local chi = workspace:GetAttribute("PhimHuyen_ChiDong")
		local a, b, c = nil, nil, nil
		if type(chi) == "string" then
			a, b, c = chi:match("^(%d+)%-(%d+)@?(%d*)$")
			a, b, c = tonumber(a), tonumber(b), tonumber(c)
		end
		if a and b then
			local bc = canhDau
			local loc: { Lenh } = {}
			for _, l in ds do
				if l.dong < a then
					if l.loai == "boicanh" then
						bc = l.noiDung
						table.clear(danSan) -- dàn cảnh trước lần đổi bối cảnh này không còn giá trị
					elseif c and l.dong >= c then
						table.insert(danSan, l)
					end
				elseif l.dong < b then
					table.insert(loc, l)
				end
			end
			-- lệnh chuyển bối cảnh nằm ngay đầu cảnh: dùng luôn làm bối cảnh mở đầu (khỏi cắt đen thừa)
			while loc[1] and loc[1].loai == "boicanh" do
				bc = loc[1].noiDung
				table.remove(loc, 1)
			end
			ds = loc
			canhDau = bc
			print(string.format("[PHIM] CHI CANH | %d-%d | %d lenh | dan san %d", a, b, #ds, #danSan))
		end
	end
	-- chỉ những nhân vật có trong kịch bản mới được tính vào khung toàn cảnh
	-- (quay một shot: cả người đã có mặt từ các shot trước của cảnh, dù shot này họ không nói gì)
	for _, l in danSan do
		if l.ai then
			l.ai.coMat = true
		end
	end
	for _, l in ds do
		if l.ai then
			l.ai.coMat = true
		end
	end
	anMauChoBien(danSan, ds)
	for _, a in danhSach do
		pcall(KhuonMat.kinh, a.model, true) -- đầu phim ai cũng đeo kính sẵn
	end
	-- diễn viên không có trong kịch bản: ẩn hẳn, không được xuất hiện trong bất kỳ khung hình nào
	for _, a in danhSach do
		if not a.coMat then
			anNgay(a, false)
		end
	end
	thamSoTia.FilterDescendantsInstances = { workspace:FindFirstChild("DienVien") :: Instance }
	dongHoPhim = os.clock()
	if canhDau then
		vaoCanh(canhDau)
	end
	-- quay một shot giữa cảnh: dàn lại trạng thái các shot trước (không diễn, không tiếng) trong màn đen
	if #danSan > 0 then
		dangDanTruoc = true
		for _, l in danSan do
			local k = if l.loai == "hanhdong" then khongDau(l.noiDung) else ""
			if laDanCanh(l) or lenhKinh(k) ~= nil or k:match("^bien thanh ") or k:match("^mat ") or k:match("^bieu cam ") or k:match("^nhin ") or k:match("^quay ve ") then
				local ok, err = pcall(chayLenh, l)
				if not ok then
					warn("[PHIM] Lỗi dàn sẵn ở dòng " .. l.dong .. ": " .. tostring(err))
				end
			elseif l.ai and k ~= "" then
				local r = k:match("^chay toi (.+)$") or k:match("^chay den (.+)$") or k:match("^chay ve (.+)$")
					or k:match("^di toi (.+)$") or k:match("^di den (.+)$") or k:match("^di ve (.+)$")
				if r then
					pcall(thucHien, l.ai, "dung o " .. r)
				end
			end
		end
		dangDanTruoc = false
	end
	-- dàn cảnh 1 trước khi màn đen mở: nhân vật đã đứng sẵn đúng chỗ khi phim bắt đầu
	dangDanTruoc = true
	local quaBoiCanh = false
	for _, l in ds do
		if laDanCanh(l) then
			pcall(chayLenh, l)
		elseif l.loai == "boicanh" then
			if quaBoiCanh or timBoiCanh(l.noiDung) ~= boiCanh then
				break
			end
			quaBoiCanh = true
		elseif l.loai == "thoai" or l.loai == "hanhdong" or l.loai == "chuyencanh" then
			break
		end
	end
	dangDanTruoc = false
	-- lớp bảo vệ (chống lún / lơ lửng / xuyên vật) chỉ bật SAU khi đã vào bối cảnh và dàn cảnh xong:
	-- chạy trước thì nó sửa chỗ đứng cũ và kéo diễn viên về bối cảnh cũ
	task.spawn(function()
		while true do
			local ok, e = pcall(baoVeMotLan)
			if not ok then
				warn("[PHIM] Lỗi lớp bảo vệ: " .. tostring(e))
			end
			task.wait(0.1)
		end
	end)
	-- gom các dòng chạy cùng lúc (dòng bắt đầu bằng +)
	local nhom: { { Lenh } } = {}
	for _, l in ds do
		if l.cungLuc and #nhom > 0 then
			table.insert(nhom[#nhom], l)
		else
			table.insert(nhom, { l })
		end
	end
	-- câu thoại cuối phim (sau nó chỉ còn chờ / chữ HẾT): đạo diễn quay gần, thấy rõ mặt
	do
		local cuoi, coHet = nil, false
		for i = #ds, 1, -1 do
			local l = ds[i]
			if l.loai == "tieude" and khongDau(l.noiDung):match("^het") then
				coHet = true
			elseif l.loai == "thoai" then
				cuoi = l
				break
			end
		end
		DienAnh.cauCuoi = if coHet then cuoi else nil
	end
	RunService:BindToRenderStep("CameraPhim", Enum.RenderPriority.Camera.Value + 1, vongLapCamera)
	-- bong bóng thoại luôn nằm sát ngay trên đỉnh đầu dù máy gần hay xa (kích thước bong bóng tính bằng điểm ảnh):
	-- cận mặt không bị đẩy ra ngoài khung, toàn cảnh không đè lên mặt
	RunService:BindToRenderStep("BongThoaiPhim", Enum.RenderPriority.Camera.Value + 2, function()
		local cam = workspace.CurrentCamera
		local vh = cam.ViewportSize.Y
		if vh < 10 then
			return
		end
		local tanF = math.tan(math.rad(cam.FieldOfView / 2))
		for _, a in danhSach do
			if (a :: any)._an then
				-- người đang ẩn: mặt mới tạo sau lúc ẩn (đổi biểu cảm khi nghe) cũng phải ẩn theo
				for _, x in a.head:GetChildren() do
					if (x:IsA("Decal") or x:IsA("Texture")) and x.LocalTransparencyModifier < 1 then
						x.LocalTransparencyModifier = 1
					elseif x:IsA("SurfaceGui") and x.Enabled then
						x.Enabled = false
					end
				end
			end
			local bb = a.head:FindFirstChild("BongThoai") :: BillboardGui?
			if bb and bb.Enabled then
				local x = a :: any
				if not x._dinhDau then
					local dinh = a.head.Size.Y / 2
					for _, p in a.model:GetDescendants() do
						if p:IsA("BasePart") and p.Parent and p.Parent:IsA("Accessory") and p.Transparency < 1 then
							local tren = p.Position.Y + p.Size.Y / 2 - a.head.Position.Y
							if tren > dinh and tren < 2.5 then
								dinh = tren
							end
						end
					end
					x._dinhDau = dinh
				end
				local d = (a.head.Position - cam.CFrame.Position).Magnitude
				local spp = 2 * d * tanF / vh -- stud trên mỗi điểm ảnh ở khoảng cách đầu
				local y = math.clamp(x._dinhDau + 0.15 + (bb.Size.Y.Offset * 0.5 + 6) * spp, 1, 7)
				-- 2026-12-23: máy thấp / qua vai -> đầu người nói ở sát mép trên hoặc mép bên khung 16:9 được quay:
				-- kéo bong bóng vào trong khung (xuống dưới, sang ngang) để chữ không bị cắt
				local vw = cam.ViewportSize.X
				local caoKhung = math.min(vh, vw * 9 / 16)
				local rongKhung = math.min(vw, vh * 16 / 9)
				local tren, trai = (vh - caoKhung) / 2, (vw - rongKhung) / 2
				local dx = 0
				local sp, truoc = cam:WorldToViewportPoint(a.head.Position + Vector3.new(0, y, 0))
				if truoc then
					local nuaCao, nuaRong = bb.Size.Y.Offset * 0.5, bb.Size.X.Offset * 0.5
					-- hạ dần tới khi mép trên bong bóng nằm trong khung (đầu người nói có thể ở ngoài khung phía trên)
					for _ = 1, 80 do
						if sp.Y - nuaCao >= tren + 44 or y <= -16 then
							break
						end
						y -= 0.25
						sp = cam:WorldToViewportPoint(a.head.Position + Vector3.new(0, y, 0))
					end
					local traiThieu = (trai + 10) - (sp.X - nuaRong)
					local phaiThua = (sp.X + nuaRong) - (trai + rongKhung - 10)
					if traiThieu > 0 then
						dx = traiThieu * spp
					elseif phaiThua > 0 then
						dx = -phaiThua * spp
					end
				end
				bb.StudsOffsetWorldSpace = Vector3.new(0, y, 0)
				bb.StudsOffset = Vector3.new(dx, 0, 0)
			end
		end
	end)
	-- 2026-12-23: quần áo 3D / tóc / phụ kiện / mặt chưa tải kịp lúc bắt đầu quay -> áo không ôm vào người
	-- (kẹt bên trong thân, chỉ lòi vài mảng). Màn còn đen: tải hết đồ của diễn viên, lỗi thì tải lại,
	-- rồi dựng lại từng lớp áo 3D cho chắc, xong mới bắt đầu phim.
	do
		local CP = game:GetService("ContentProvider")
		local mo: { Instance } = {}
		for _, a in danhSach do
			if a.model and a.model.Parent then
				table.insert(mo, a.model)
			end
		end
		local function taiMotLan(): (number, boolean)
			local loi, xong = 0, false
			task.spawn(function()
				pcall(function()
					CP:PreloadAsync(mo, function(_, st)
						if st ~= Enum.AssetFetchStatus.Success then
							loi += 1
						end
					end)
				end)
				xong = true
			end)
			local t = os.clock()
			while not xong and os.clock() - t < 130 do -- mạng nghẽn: Roblox tự bỏ cuộc sau 120 giây
				task.wait(0.1)
			end
			return loi, xong
		end
		local loi, xong = taiMotLan()
		-- 2026-12-25: thiếu đồ thì KHÔNG quay (trước đây hết 15 giây vẫn quay -> nhân vật mất quần áo cả phim).
		-- Hết giờ = mạng nghẽn: thử lại tới 8 phút. Lỗi cố định (món đồ bị Roblox gỡ): thử 6 lần rồi thôi.
		local dau, lan = os.clock(), 1
		while not (loi == 0 and xong) do
			if os.clock() - dau > 480 or (xong and lan >= 6) then
				break
			end
			print(string.format("[PHIM] CHO TAI DO | lan %d | loi %d", lan, loi))
			task.wait(math.min(2 * lan, 8))
			lan += 1
			loi, xong = taiMotLan()
		end
		if not xong then
			print("[PHIM] THIEU DO")
			local bao = Goc:FindFirstChild("PhimXong")
			if bao then
				(bao :: RemoteEvent):FireServer()
			end
			return
		end
		-- dựng lại lớp áo 3D: tắt rồi bật lại để Roblox ôm áo vào người theo đồ đã tải xong
		local lop: { WrapLayer } = {}
		for _, m in mo do
			for _, d in m:GetDescendants() do
				if d:IsA("WrapLayer") and d.Enabled then
					table.insert(lop, d)
				end
			end
		end
		-- 2026-12-25: tắt 2 khung hình rồi bật thì lúc máy nặng Roblox gộp mất, áo không được may lại -> co rúm, thân teo.
		-- Tắt đủ lâu (>= 0,5 giây và 15 khung), chờ may xong, làm 2 vòng.
		local function nghi(giay: number, khung0: number)
			local t = os.clock()
			local n = 0
			while os.clock() - t < giay or n < khung0 do
				RunService.RenderStepped:Wait()
				n += 1
			end
		end
		nghi(0.5, 15)
		for _ = 1, 2 do
			for _, w in lop do
				pcall(function()
					w.Enabled = false
				end)
			end
			nghi(0.5, 15)
			for _, w in lop do
				pcall(function()
					w.Enabled = true
				end)
			end
			nghi(1, 30)
		end
		print(string.format("[PHIM] TAI DO | %d dien vien | %d lop ao | loi %d%s", #mo, #lop, loi, xong and "" or " | het gio"))
	end
	task.wait(1)
	local den = manHinh:FindFirstChild("Den") :: Frame
	-- cắt dứt khoát từ màn đen -> tool quay phim dò đúng khoảnh khắc bắt đầu để khớp tiếng
	RunService.RenderStepped:Wait()
	den.BackgroundTransparency = 1
	T0 = os.clock()
	print("[PHIM] BAT DAU")
	for _, g in nhom do
		if SB then
			-- shot mới (lệnh Camera, đổi bối cảnh, CUT): shot trước chưa có ảnh thì chụp nốt khung cuối của nó
			local moi = false
			for _, l in g do
				if laShot(l) or l.loai == "boicanh" or (l.loai == "chuyencanh" and (khongDau(l.noiDung):match("^cut") or khongDau(l.noiDung):match("^cat cut") or khongDau(l.noiDung):match("^vut"))) then
					moi = true
				end
			end
			if moi then
				if sbCho and sbDaDien and not dangDen then
					sbChup(sbDongCuoi)
				end
				sbCho = true
				sbDaDien = false
			end
			for _, l in g do
				if l.loai == "thoai" or l.loai == "tieude" or l.loai == "cho" or (l.loai == "hanhdong" and not laDanCanh(l)) then
					sbDaDien = true
				end
			end
		end
		-- sau VỤT: nhóm chỉ dàn cảnh thì không đổi góc (để cảnh diễn đầu tiên mới quét máy vào)
		local chiDanVut = false
		if dangVut then
			chiDanVut = true
			for _, l in g do
				if not (laDanCanh(l) or l.loai == "boicanh") then
					chiDanVut = false
				end
			end
			if not chiDanVut then
				for _, l in g do
					if not (l.loai == "camera" or l.loai == "chuyencanh" or l.loai == "boicanh" or laDanCanh(l)) then
						dangVut = false
						break
					end
				end
			end
		end
		if not chiDanVut then
			chonGocNhom(g)
		end
		-- sau CUT: dàn cảnh trong màn đen, tới lệnh diễn đầu tiên mới sáng lại
		if dangDen then
			local chiDan = true
			for _, l in g do
				if not (l.loai == "camera" or l.loai == "boicanh" or l.loai == "chuyencanh" or laDanCanh(l)
					or (l.loai == "hieuung" and khongDau(l.noiDung):match("^the"))) then
					chiDan = false
					break
				end
			end
			if not chiDan then
				dangDen = false
				snap = true
				if catNgay then
					catNgay = false
					RunService.RenderStepped:Wait()
					den.BackgroundTransparency = 1
				else
					task.wait(0.1)
					doi(tween(den, { BackgroundTransparency = 1 }, 0.35))
				end
			end
		end
		if SB then
			-- storyboard = DÀN CẢNH, không diễn: chỉ đặt bối cảnh, vị trí nhân vật, hướng nhìn, biểu cảm, góc máy
			-- rồi chụp đúng khung hình lúc shot bắt đầu diễn (để duyệt bố cục trước khi quay thật)
			local dien1: any = nil
			dangDanTruoc = true
			for _, l in g do
				local k = if l.loai == "hanhdong" then khongDau(l.noiDung) else ""
				if l.loai == "camera" or l.loai == "boicanh" or l.loai == "chuyencanh" or laDanCanh(l)
					or k:match("^mat ") or k:match("^bieu cam ") or k:match("^nhin ") or k:match("^quay ve ") then
					local ok, err = pcall(chayLenh, l)
					if not ok then
						warn("[PHIM] Lỗi ở dòng " .. l.dong .. ": " .. tostring(err))
					end
				elseif l.loai == "thoai" or l.loai == "tieude" or l.loai == "cho" or l.loai == "hanhdong" then
					dien1 = dien1 or l
					if l.loai == "thoai" and l.ai and l.cx then
						pcall(KhuonMat.dat, l.ai.head, l.cx) -- mặt đúng cảm xúc câu thoại, không bong bóng chữ
					end
				end
			end
			dangDanTruoc = false
			if dien1 and sbCho then
				dangDen = false
				den.BackgroundTransparency = 1
				snap = true
				task.wait(0.6) -- máy quay vào đúng góc, mặt kịp hiện
				sbChup(dien1.dong)
			end
			-- di chuyển trong shot: không diễn, đặt luôn tới đích để shot sau đứng đúng chỗ
			dangDanTruoc = true
			for _, l in g do
				if l.loai == "hanhdong" and l.ai then
					local k = khongDau(l.noiDung)
					local r = k:match("^chay toi (.+)$") or k:match("^chay den (.+)$") or k:match("^chay ve (.+)$")
						or k:match("^di toi (.+)$") or k:match("^di den (.+)$") or k:match("^di ve (.+)$")
					if r then
						pcall(thucHien, l.ai, "dung o " .. r)
					end
				end
			end
			dangDanTruoc = false
		else
			local conLai = #g
			for _, l in g do
				task.spawn(function()
					local ok, err = pcall(chayLenh, l)
					if not ok then
						warn("[PHIM] Lỗi ở dòng " .. l.dong .. ": " .. tostring(err))
					end
					conLai -= 1
				end)
			end
			while conLai > 0 do
				task.wait()
			end
		end
	end
	if SB then
		if sbCho and sbDaDien then
			sbChup(sbDongCuoi)
		end
		local sk = Goc:FindFirstChild("SbSuKien") :: RemoteEvent?
		if sk then
			sk:FireServer("__het")
		end
	end
	-- kết: màn đen ngắn để tool quay phim đo đúng khung hình
	task.wait(0.8)
	local td = manHinh:FindFirstChild("TieuDe") :: TextLabel
	td.TextTransparency = 1
	local vien = td:FindFirstChildOfClass("UIStroke")
	if vien then
		vien.Transparency = 1
	end
	for _, a in danhSach do
		local bb = a.head:FindFirstChild("BongThoai")
		if bb then
			(bb :: BillboardGui).Enabled = false
		end
	end
	den.BackgroundTransparency = 0
	RunService.RenderStepped:Wait()
	print(string.format("[PHIM] KET THUC | %.2f", os.clock() - T0))
	if DienAnh.hienLaiHet then
		pcall(DienAnh.hienNguoiHet)
		pcall(DienAnh.hienLaiHet)   -- vật che máy đã ẩn tạm: hiện lại hết
	end
	-- báo máy chủ: nếu Play do tool tự bấm thì tự dừng sau vài giây
	local xong = Goc:FindFirstChild("PhimXong")
	if xong then
		(xong :: RemoteEvent):FireServer()
	end
end

-- STORYBOARD = DÀN CẢNH TRONG CHẾ ĐỘ EDIT (không bấm Play, không diễn):
-- từng shot: đặt bối cảnh, chỗ đứng (đứng ở / vào vị trí / vắng mặt), hướng nhìn, biểu cảm và góc máy
-- đúng như lúc quay thật, rồi gọi chup(dòng, số ảnh) để tool chụp. Plugin bọc toàn bộ trong ChangeHistory và
-- huỷ khi xong nên place trở lại y như cũ. Di chuyển (chạy/đi tới) được đặt thẳng tới đích cho shot sau.
function D.danCanh(vanBan: string, chup: (number, number) -> ())
	SB = true -- không in [SFX], không chờ lâu
	DienAnh.chiDanCanh = true
	napDienVien()
	local ds = phanTich(vanBan)
	for _, l in ds do
		if l.ai then
			l.ai.coMat = true
		end
	end
	anMauChoBien({}, ds)
	-- diễn viên không có trong kịch bản: ẩn hẳn, không được xuất hiện trong bất kỳ khung hình nào
	for _, a in danhSach do
		if not a.coMat then
			anNgay(a, false)
		end
	end
	thamSoTia.FilterDescendantsInstances = { workspace:FindFirstChild("DienVien") :: Instance }
	if canhDau then
		pcall(vaoCanh, canhDau)
	end
	local nhom: { { Lenh } } = {}
	for _, l in ds do
		if l.cungLuc and #nhom > 0 then
			table.insert(nhom[#nhom], l)
		else
			table.insert(nhom, { l })
		end
	end
	local function huong(a: DienVien, r: string)
		local diem = timDiem(a, r)
		if diem then
			local p = a.root.Position
			local d = phang(diem - p)
			if d.Magnitude > 0.05 then
				a.root.CFrame = CFrame.lookAt(p, p + d)
			end
		end
	end
	local soAnh = 0
	local daChup = false
	for _, g in nhom do
		for _, l in g do
			if laShot(l) or l.loai == "boicanh" or (l.loai == "chuyencanh" and (khongDau(l.noiDung):match("^cut") or khongDau(l.noiDung):match("^cat cut") or khongDau(l.noiDung):match("^vut"))) then
				daChup = false -- shot mới
			end
		end
		chonGocNhom(g)
		local dien1: Lenh? = nil
		dangDanTruoc = true -- đứng ở: đặt tức thì, không đi bộ tới
		for _, l in g do
			local k = if l.loai == "hanhdong" then khongDau(l.noiDung) else ""
			local ok, err = pcall(function()
				if l.loai == "boicanh" then
					if timBoiCanh(l.noiDung) ~= boiCanh then
						vaoCanh(l.noiDung)
					end
				elseif l.loai == "camera" then
					if not (DienAnh.daXuLy and DienAnh.daXuLy(l)) then
						lenhCamera(l.noiDung)
					end
				elseif l.loai == "hanhdong" and l.ai then
					local r = k:match("^nhin (.+)$") or k:match("^quay ve (.+)$")
					if laDanCanh(l) then
						thucHien(l.ai, l.noiDung)
					elseif k:match("^mat ") or k:match("^bieu cam ") then
						KhuonMat.dat(l.ai.head, camXuc(k:gsub("^mat ", ""):gsub("^bieu cam ", "")) or "binhthuong")
					elseif r then
						huong(l.ai, r)
					else
						dien1 = dien1 or l
					end
				elseif l.loai == "thoai" and l.ai then
					dien1 = dien1 or l
					if l.cx then
						KhuonMat.dat(l.ai.head, l.cx)
					end
				end
			end)
			if not ok then
				warn("[PHIM] Dàn cảnh lỗi ở dòng " .. l.dong .. ": " .. tostring(err))
			end
		end
		dangDanTruoc = false
		if dien1 and not daChup then
			daChup = true
			local m = camTam or camCoSo
			if (m :: any).t0 then
				(m :: any).t0 = os.clock() - 0.5 -- góc "lao vào": chụp lúc máy đã vào tới mặt
			end
			local ok, cf = pcall(tinhCam, m)
			if ok and cf then
				camera.CFrame = cf
				camera.FieldOfView = if m.kieu == "da" and DienAnh.fov then DienAnh.fov(m) elseif m.kieu == "rieng" then (m :: any).ong else 60
			end
			soAnh += 1
			chup(dien1.dong, soAnh)
		end
		-- di chuyển trong shot: không diễn, đặt thẳng tới đích để shot sau đứng đúng chỗ
		dangDanTruoc = true
		for _, l in g do
			if l.loai == "hanhdong" and l.ai then
				local k = khongDau(l.noiDung)
				local r = k:match("^chay toi (.+)$") or k:match("^chay den (.+)$") or k:match("^chay ve (.+)$")
					or k:match("^di toi (.+)$") or k:match("^di den (.+)$") or k:match("^di ve (.+)$")
				if r then
					pcall(thucHien, l.ai, "dung o " .. r)
				elseif k:match("^bien thanh ") or lenhKinh(k) ~= nil then
					pcall(thucHien, l.ai, l.noiDung)
				end
			end
		end
		dangDanTruoc = false
	end
	return soAnh
end

return D
