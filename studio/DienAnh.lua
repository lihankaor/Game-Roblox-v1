-- DienAnh: "đạo diễn hình ảnh" cho phim
--  * tự cắt cảnh nhanh (mỗi 1-2 giây) với nhiều góc máy: sát mặt, góc thấp, qua vai, nghiêng,
--    máy lao vào mặt, quay đuổi sau lưng / trước mặt / bên cạnh, toàn cảnh thấp...
--  * hiệu ứng 2D phủ màn hình: tia tốc độ, viền lửa, tia nổ, pháo giấy, !!!, ???, mũi tên, tim, chớp
--  * màu phim rực rỡ
-- Kịch bản cũ chạy được ngay: góc máy và hiệu ứng tự chọn theo cảm xúc lời thoại và tên hành động.
-- Tool ghi module này vào ReplicatedStorage.PhimHuyen khi Nạp phim; DaoDien require nó.

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local M = {}
local C: any = nil -- ngữ cảnh do DaoDien truyền vào (khoiTao)
local camera = workspace.CurrentCamera

M.bat = true -- đạo diễn tự động (Camera: đạo diễn tắt / đạo diễn bật)
M.nhip = 1.6 -- số giây trung bình của một cảnh (Camera: nhịp nhanh / vừa / chậm)

---------------------------------------------------------------- tiện ích
local function tw(obj: Instance, props: any, t: number, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local x = TweenService:Create(obj, TweenInfo.new(math.max(t, 0.01), style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	x:Play()
	return x
end
local function phang(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end
local function xoayY(v: Vector3, deg: number): Vector3
	return CFrame.Angles(0, math.rad(deg), 0) * v
end
local function huongMat(a): Vector3
	local lv = phang(a.root.CFrame.LookVector)
	return if lv.Magnitude > 0.01 then lv.Unit else Vector3.new(0, 0, 1)
end
-- bộ ngẫu nhiên riêng của đạo diễn: mỗi nhóm lệnh gieo lại theo số dòng kịch bản
-- -> cùng một đoạn kịch bản luôn ra cùng góc máy (storyboard duyệt góc nào, lúc quay ra đúng góc đó)
local RNG = Random.new()
local function ngauNhien(ds: { any }): any
	return ds[RNG:NextInteger(1, #ds)]
end
local function coMat(): { any }
	local t = {}
	for _, a in C.danhSach do
		if a.coMat and a.model.Parent then
			table.insert(t, a)
		end
	end
	return t
end
local function canNhat(a, bo: any?): any
	local tot, kc = nil, 16
	for _, b in coMat() do
		if b ~= a and b ~= bo then
			local d = (b.root.Position - a.root.Position).Magnitude
			if d < kc then
				tot, kc = b, d
			end
		end
	end
	return tot
end
-- tên nhân vật xuất hiện trong câu (để biết "nhìn Max", "đấm Duke"...)
local function nguoiTrongCau(k: string, bo: any?): any
	local tot, dai = nil, 0
	for ten, b in C.dienVien do
		if b ~= bo and #ten > dai and (" " .. k .. " "):find(" " .. ten .. " ", 1, true) then
			tot, dai = b, #ten
		end
	end
	return tot
end
local function coChu(k: string, ds: { string }): boolean
	local s = " " .. k .. " "
	for _, w in ds do
		if s:find(" " .. w, 1, true) then
			return true
		end
	end
	return false
end

---------------------------------------------------------------- góc máy
-- m = { kieu = "da", loai, a, b, ben (±1), t0, noi (đang nói), truc = true }
-- 2026-12-23 học kênh gốc: máy THẤP (ngang ngực/gối) + ỐNG KÍNH RỘNG + đứng GẦN -> nhân vật to, hơi ngước lên,
-- vẫn thấy hậu cảnh và người khác nhỏ phía sau (trước đây ống hẹp 50-55 nhìn ngang đầu nên hình phẳng)
local FOV = { sat = 62, can2 = 64, thap = 68, nghieng = 64, trung = 66, quavai = 62, lao = 60, sau = 68, truoc = 66,
	ben = 62, toan = 60, toanthap = 64, tren = 62, doi = 60, lung = 70 }

-- 2026-12-23: toàn cảnh chỉ gom NHÓM người quanh nhân vật chính của cảnh (trong 18 stud), không gom cả người
-- đứng tít xa (dàn sẵn cho shot sau) -> trước đây máy lùi rất xa, nhân vật bé tí giữa đồng cỏ
local function nhomQuanh(a): { any }
	local ds = coMat()
	if not (a and a.root and a.model.Parent) then
		return ds
	end
	local gan = {}
	for _, b in ds do
		if b == a or (b.root.Position - a.root.Position).Magnitude < 18 then
			table.insert(gan, b)
		end
	end
	return if #gan > 0 then gan else ds
end
local function tamCoMat(chinh: any?): (Vector3, number)
	local ds = nhomQuanh(chinh)
	local tong = Vector3.zero
	for _, a in ds do
		tong += a.root.Position
	end
	local tam = tong / math.max(#ds, 1)
	local xa = 0
	for _, a in ds do
		xa = math.max(xa, (a.root.Position - tam).Magnitude)
	end
	return tam, xa
end

-- góc máy có bị người/xe/vật chắn giữa máy và nhân vật không
local tiaChe = RaycastParams.new()
tiaChe.FilterType = Enum.RaycastFilterType.Exclude
local function boQua(ds: { Instance }, b)
	if b and b.model then
		table.insert(ds, b.model)
		if b.xe and b.xe.model then
			table.insert(ds, b.xe.model)
		end
	end
end
-- vật có thật sự chắn tầm nhìn không (bỏ qua vật trong suốt, vùng vô hình)
local function chanThat(kq: RaycastResult?): boolean
	if not kq then
		return false
	end
	local p = kq.Instance
	if p:IsA("BasePart") and (p.Transparency >= 0.85 or p.LocalTransparencyModifier >= 0.85) then
		return false
	end
	return true
end
local trongKhoi = OverlapParams.new()
trongKhoi.FilterType = Enum.RaycastFilterType.Exclude
-- máy có đang nằm lọt trong tường / cây / xe không
local function kepTrongVat(pos: Vector3, bo: { Instance }): boolean
	trongKhoi.FilterDescendantsInstances = bo
	for _, p in workspace:GetPartBoundsInRadius(pos, 0.4, trongKhoi) do
		if p.Transparency < 0.85 and (p.CanCollide or p.Size.Magnitude > 3) then
			return true
		end
	end
	return false
end
-- 2026-12-22: máy có nằm trong / sát rạt NGƯỜI nào không (kể cả người đang được quay, tóc, mũ, tay chân).
-- kepTrongVat bỏ qua người được quay và mọi bộ phận không va chạm (tóc, tay chân R15) nên trước đây máy
-- chui vào tóc người đứng trước, vào nắm tay người đang leo mà không biết -> phạt nặng để chọn góc khác.
local trongNguoiTham = OverlapParams.new()
trongNguoiTham.FilterType = Enum.RaycastFilterType.Include
local function trongNguoi(pos: Vector3): boolean
	local ds = {}
	for _, a in coMat() do
		table.insert(ds, a.model)
		if a.xe and a.xe.model then
			table.insert(ds, a.xe.model)
		end
	end
	if #ds == 0 then
		return false
	end
	trongNguoiTham.FilterDescendantsInstances = ds
	for _, p in workspace:GetPartBoundsInRadius(pos, 0.8, trongNguoiTham) do
		if p.Transparency < 0.85 and p.LocalTransparencyModifier < 0.85 and p.Name ~= "HumanoidRootPart" then
			-- hộp bao chạm bán kính: đo kỹ khoảng cách thật tới khối (đầu/tóc tròn thì hộp to hơn thật)
			local l = p.CFrame:PointToObjectSpace(pos)
			local h = p.Size / 2
			local gan = Vector3.new(math.clamp(l.X, -h.X, h.X), math.clamp(l.Y, -h.Y, h.Y), math.clamp(l.Z, -h.Z, h.Z))
			if (l - gan).Magnitude < 0.6 then
				return true
			end
		end
	end
	return false
end
M.trongNguoi = trongNguoi

-- đếm số điểm trên người bị chắn (đầu, tóc, ngực, hai bên vai) + máy kẹt trong vật / trong người
local function soChe(cf: CFrame, diem: { Vector3 }, bo: { Instance }): number
	tiaChe.FilterDescendantsInstances = bo
	local cam = cf.Position
	local n = 0
	for _, p in diem do
		local tu = cam - p
		-- bỏ 0,4 stud sát máy để mép vật ngay sau máy không tính là che
		if tu.Magnitude > 0.5 and chanThat(workspace:Raycast(p, tu - tu.Unit * 0.4, tiaChe)) then
			n += 1
		end
	end
	if kepTrongVat(cam, bo) then
		n += 10
	end
	if trongNguoi(cam) then
		n += 10
	end
	return n
end
local function biChe(cf: CFrame, diem: { Vector3 }, bo: { Instance }): boolean
	return soChe(cf, diem, bo) > 0
end
-- các điểm cần thấy rõ của một nhân vật, theo hướng máy (2 vai lấy vuông góc với tia nhìn)
local function diemNguoi(a, cam: Vector3?): { Vector3 }
	local h, r = a.head.Position, a.root.Position
	local ds = { h, h + Vector3.new(0, 0.55, 0), r + Vector3.new(0, 0.4, 0) }
	if cam then
		local v = phang(r - cam)
		if v.Magnitude > 0.1 then
			local ngang = Vector3.new(-v.Z, 0, v.X).Unit * 0.75
			table.insert(ds, r + Vector3.new(0, 0.6, 0) + ngang)
			table.insert(ds, r + Vector3.new(0, 0.6, 0) - ngang)
		end
	end
	return ds
end

-- 2026-12-23 ĐIỂM MÙ: trước đây chỉ dò tia tới đầu/vai người được quay, nên cột gỗ / cây / biển đứng sát
-- máy che nửa khung hình vẫn lọt (video trom_trung). Giờ bắn thêm chùm tia ra phía trước ống kính:
-- vật đặc (không phải mặt đất) nằm trong khoảng máy -> nhân vật là vật chắn khung.
-- (tia phủ tới sát mép khung 16:9 được quay: ống rộng 60-70 độ -> mép ngang ~1.1-1.25, mép dọc ~0.6-0.7)
local CHUM = { { 0, 0, 3 }, { 0.5, 0, 1 }, { -0.5, 0, 1 }, { 0.95, 0, 1 }, { -0.95, 0, 1 }, { 0, 0.42, 1 }, { 0, -0.3, 1 },
	{ 0.6, 0.38, 1 }, { -0.6, 0.38, 1 }, { 0.6, -0.26, 1 }, { -0.6, -0.26, 1 }, { 0.95, 0.4, 1 }, { -0.95, 0.4, 1 },
	{ 1.15, 0, 1 }, { -1.15, 0, 1 }, { 1.15, 0.38, 1 }, { -1.15, 0.38, 1 }, { 1.15, -0.3, 1 }, { -1.15, -0.3, 1 } }
local function chanKhung(cf: CFrame, kc: number, bo: { Instance }): number
	tiaChe.FilterDescendantsInstances = bo
	local xa = math.clamp(kc - 1.4, 0.8, 6)
	local n = 0
	for _, o in CHUM do
		local dir = (cf.LookVector + cf.RightVector * o[1] + cf.UpVector * o[2]).Unit
		local kq = workspace:Raycast(cf.Position, dir * xa, tiaChe)
		if chanThat(kq) and (kq :: RaycastResult).Normal.Y < 0.7 then
			-- người lấp ló sát ống kính (tóc, vai ở mép khung) xấu hơn vật: tính gấp đôi
			local md = (kq :: RaycastResult).Instance:FindFirstAncestorOfClass("Model")
			n += if md and md:FindFirstChildOfClass("Humanoid") then o[3] * 2 else o[3]
		end
	end
	return n
end
-- người đứng trước máy (qua vai / nhìn theo) có đang che mặt người ở xa không
local tiaNguoi = RaycastParams.new()
tiaNguoi.FilterType = Enum.RaycastFilterType.Include
local function nguoiCheMat(cam: Vector3, truoc, xa): boolean
	if not (truoc and xa and truoc.model.Parent and xa.model.Parent) then
		return false
	end
	tiaNguoi.FilterDescendantsInstances = { truoc.model }
	for _, p in { xa.head.Position, xa.head.Position + Vector3.new(0, 0.45, 0) } do
		local kq = workspace:Raycast(p, cam - p, tiaNguoi)
		if kq and (kq.Instance :: BasePart).Transparency < 0.85 then
			return true
		end
	end
	return false
end

-- dựng khung hình theo loại cảnh; lech = góc xoay thêm (độ), nang = nâng máy (stud)
local function dungGoc(m, lech: number, nang: number): CFrame?
	local loai = m.loai
	local troi = os.clock() - (m.t0 or os.clock())
	local ben = m.ben or 1
	local quay = ben * math.min(troi, 6) * 2.2 + lech -- máy trôi chậm quanh nhân vật cho cảnh "sống"
	local len = Vector3.new(0, nang, 0)
	if loai == "toan" or loai == "toanthap" then
		local tam, xa = tamCoMat(m.a)
		local kc = math.max(if loai == "toan" then 18 else 14, xa * 1.5) - math.min(troi, 6) * 0.35
		local h = Vector3.new(0.45 * ben, if loai == "toan" then 0.38 else 0.06, 1)
		local hg = xoayY(h, quay).Unit
		local pos = tam + hg * kc
		if loai == "toanthap" then
			pos = Vector3.new(pos.X, tam.Y - 1.6, pos.Z)
		end
		return CFrame.lookAt(pos + len, tam + Vector3.new(0, if loai == "toan" then 1 else 2.5, 0))
	end
	local a = m.a
	if not a or not a.model.Parent then
		return nil
	end
	local h = a.head.Position
	local r = a.root.Position
	local f = huongMat(a)
	-- 2026-12-22: người đang NẰM (ngã, ngất): góc cận tính theo hướng mặt người đứng nên máy dí sát vào mũ/thân.
	-- Luôn quay từ trên chéo xuống, đủ xa thấy cả người và mặt (trừ toàn cảnh / two-shot / qua vai)
	if a.trangThai == "nam" and loai ~= "doi" and loai ~= "quavai" then
		local tam = (h + r) / 2
		local hg = xoayY(Vector3.new(0.55 * ben, 0, 1).Unit, quay)
		return CFrame.lookAt(tam + hg * 4.5 + Vector3.new(0, 6.5, 0) + len, tam)
	end
	-- bong bóng thoại tự bám sát đỉnh đầu theo khoảng cách máy (DaoDien) nên chỉ cần chừa ít:
	-- mặt nằm quanh 1/3 trên khung như kênh gốc, không để trời chiếm nửa hình
	local nhinLen = if m.noi then 0.5 else 0.2
	if loai == "sat" then
		local kc = (if m.noi then 4.4 else 3.7) - math.min(troi, 4) * 0.1
		local hg = xoayY(f, ben * 18 + quay)
		return CFrame.lookAt(h + hg * kc + Vector3.new(0, -0.55, 0) + len, h + Vector3.new(0, nhinLen * 0.8, 0))
	elseif loai == "can2" then
		local hg = xoayY(f, ben * 26 + quay)
		return CFrame.lookAt(h + hg * 6 + Vector3.new(0, -1, 0) + len, h + Vector3.new(0, nhinLen - 0.3, 0))
	elseif loai == "thap" then
		local hg = xoayY(f, ben * 24 + quay)
		local pos = phang(r) + hg * 6.2 + Vector3.new(0, r.Y - 1.3, 0) + len
		return CFrame.lookAt(pos, h + Vector3.new(0, nhinLen * 0.6, 0))
	elseif loai == "nghieng" then
		local hg = xoayY(f, ben * 30 + quay)
		return CFrame.lookAt(h + hg * 5.4 + Vector3.new(0, -0.6, 0) + len, h + Vector3.new(0, nhinLen, 0)) * CFrame.Angles(0, 0, math.rad(ben * 15))
	elseif loai == "trung" then
		-- trung cảnh (thấy tới đầu gối): máy ngang ngực, hơi ngước lên như kênh gốc
		local hg = xoayY(f, ben * 26 + quay)
		local pos = phang(r) + hg * 8 + Vector3.new(0, r.Y + 0.1, 0) + len
		return CFrame.lookAt(pos, r + Vector3.new(0, 1 + (if m.noi then 0.6 else 0), 0))
	elseif loai == "doi" then
		-- khung hai người (two-shot): máy đứng vuông góc với trục hai người, cùng phía trục đã chọn
		local b = m.b
		if not b or not b.model.Parent then
			return nil
		end
		local bh = b.head.Position
		local d = phang(bh - h)
		if d.Magnitude < 0.5 then
			return nil
		end
		local giua = (h + bh) / 2
		local vuong = Vector3.new(-d.Z, 0, d.X).Unit * ben
		local kc = math.max(8, d.Magnitude * 1.25 + 4.5) - math.min(troi, 6) * 0.2
		local hg = xoayY(vuong, quay * 0.6)
		local pos = giua + hg * kc + Vector3.new(0, -0.6, 0) + len
		return CFrame.lookAt(pos, giua + Vector3.new(0, -0.3 + (if m.noi then 0.6 else 0), 0))
	elseif loai == "quavai" then
		local b = m.b
		if not b or not b.model.Parent then
			return nil
		end
		local bh = b.head.Position
		local d = phang(h - bh)
		if d.Magnitude < 0.5 then
			return nil
		end
		d = d.Unit
		local phai = Vector3.new(-d.Z, 0, d.X)
		local benVai = if lech < 0 then -ben else ben -- thử vai bên kia nếu bị che
		-- người đứng trước máy to (Tank...) thì máy ra xa vai hơn, không chui vào tóc/vai
		local sz = b.model:GetExtentsSize()
		local nuaB = math.clamp(math.max(sz.X, sz.Z) / 2, 1, 4)
		local pos = bh - d * (1.7 + nuaB * 0.5) + phai * benVai * math.max(1.6, nuaB + 0.6) + Vector3.new(0, -0.35, 0) + len
		return CFrame.lookAt(pos, h + Vector3.new(0, nhinLen * 0.5, 0))
	elseif loai == "lung" then
		-- NHÌN THEO (kênh gốc dùng rất nhiều): máy thấp sau lưng nhân vật, lưng/vai họ to ở góc dưới khung,
		-- nhìn qua họ về phía người/vật họ đang đối mặt -> người xem đứng cùng phía nhân vật
		local b = m.b
		local dich = if b and b.model.Parent then b.head.Position else h + f * 14
		local d = phang(dich - h)
		if d.Magnitude < 0.5 then
			d = f
		end
		d = d.Unit
		local phai = Vector3.new(-d.Z, 0, d.X)
		local sz = a.model:GetExtentsSize()
		local nua = math.clamp(math.max(sz.X, sz.Z) / 2, 1, 4)
		local pos = phang(r) + Vector3.new(0, r.Y + 0.3, 0) - d * (2.6 + nua * 0.6) + phai * ben * (nua + 0.8) + len
		return CFrame.lookAt(pos, dich + Vector3.new(0, -0.4, 0))
	elseif loai == "lao" then
		-- máy lao vụt vào mặt rồi dừng
		local k = math.clamp(troi / 0.3, 0, 1)
		k = 1 - (1 - k) ^ 3
		local kc = 12 - (12 - (if m.noi then 4.6 else 3.9)) * k
		local hg = xoayY(f, ben * 14 + lech)
		return CFrame.lookAt(h + hg * kc + Vector3.new(0, -0.4, 0) + len, h + Vector3.new(0, nhinLen * 0.8, 0))
	elseif loai == "sau" then
		local sau = xoayY(-f, lech)
		return CFrame.lookAt(r + sau * 6 + Vector3.new(0, 1.5, 0) + xoayY(f, 90) * ben * 1.3 + len, r + f * 8 + Vector3.new(0, 1.2, 0))
	elseif loai == "truoc" then
		local pos = r + xoayY(f, ben * 12 + lech) * 6.5
		pos = Vector3.new(pos.X, r.Y - a.caoGoc + 1.2, pos.Z) + len
		return CFrame.lookAt(pos, h + Vector3.new(0, 0.3, 0))
	elseif loai == "ben" then
		local phai = xoayY(f, 90 * ben + lech)
		return CFrame.lookAt(r + phai * 9.5 + f * 1.5 + Vector3.new(0, 1.4, 0) + len, r + f * 1.8 + Vector3.new(0, 0.8, 0))
	elseif loai == "tren" then
		local hg = xoayY(f, ben * 25 + quay)
		return CFrame.lookAt(h + hg * 4.5 + Vector3.new(0, 7.5, 0) + len, r + Vector3.new(0, 0.5, 0))
	end
	return nil
end

-- các cách né khi bị che: xoay quanh nhân vật, rồi nâng máy lên
local THU_NE = { { 0, 0 }, { 30, 0 }, { -30, 0 }, { 60, 0 }, { -60, 0 }, { 0, 2.2 }, { 30, 2.2 }, { -30, 2.2 },
	{ 95, 0 }, { -95, 0 }, { 0, 4.5 }, { 60, 4.5 }, { -60, 4.5 }, { 130, 1.5 }, { -130, 1.5 } }

-- chừa khoảng trống phía trước mặt (look room / bố cục 1/3): ngắm lệch về hướng nhân vật nhìn
local KHOANG_TRUOC = { sat = 0.55, can2 = 0.85, lao = 0.5, thap = 0.8, trung = 1.3, quavai = 0.35 }
local function chuaKhoang(cf: CFrame, m): CFrame
	local k = KHOANG_TRUOC[m.loai]
	local a = m.a
	if not k or not a then
		return cf
	end
	local pos = cf.Position
	local dich = a.head.Position
	local kc = (dich - pos).Magnitude
	local tam = pos + cf.LookVector * kc
	local v = cf.LookVector
	local f = huongMat(a)
	local ngang = phang(f - v * f:Dot(v))
	if ngang.Magnitude < 0.05 then
		return cf -- nhìn thẳng vào máy: để giữa khung
	end
	local lech = ngang.Unit * k * math.min(1, ngang.Magnitude * 1.5)
	return CFrame.lookAt(pos, tam + lech)
end

-- những điểm phải thấy rõ trong khung + những người được phép đứng sát máy
local function canThay(m, cam: Vector3?): ({ Vector3 }, { Instance })
	local bo: { Instance } = {}
	local diem: { Vector3 } = {}
	if m.loai == "toan" or m.loai == "toanthap" then
		for _, b in nhomQuanh(m.a) do
			boQua(bo, b)
			table.insert(diem, b.head.Position)
		end
		-- toàn cảnh: chỉ cần thấy đầu mọi người, không cần ai đứng sát máy được phép che
		return diem, {}
	end
	local a = m.a
	boQua(bo, a)
	if m.loai == "lung" then
		if m.b and m.b.model.Parent then
			boQua(bo, m.b)
			for _, p in diemNguoi(m.b, cam) do
				table.insert(diem, p)
			end
		end
		return diem, bo
	end
	for _, p in diemNguoi(a, cam) do
		table.insert(diem, p)
	end
	if m.loai == "quavai" then
		boQua(bo, m.b) -- vai người đứng trước máy là cố ý
	elseif m.loai == "doi" and m.b then
		boQua(bo, m.b)
		for _, p in diemNguoi(m.b, cam) do
			table.insert(diem, p)
		end
	end
	return diem, bo
end

function M.tinhCam(m): CFrame?
	local a = m.a
	local toan = m.loai == "toan" or m.loai == "toanthap"
	if not toan and (not a or not a.model.Parent) then
		return nil
	end
	-- 4 lần mỗi giây kiểm tra lại có bị che không (người, xe, tường, cây, máy kẹt trong vật)
	if not m.ne or os.clock() >= (m.kiemTra or 0) then
		m.kiemTra = os.clock() + 0.25
		local function cham(t): number
			local cf = dungGoc(m, t[1], t[2])
			if not cf then
				return math.huge
			end
			local diem, bo = canThay(m, cf.Position)
			if toan then
				-- toàn cảnh: bỏ qua cả diễn viên khi dò vật chắn (người đứng trước người là bình thường)
				for _, b in coMat() do
					boQua(bo, b)
				end
			end
			-- điểm phạt: mỗi điểm bị che rất nặng; lệch xa góc gốc / nâng máy cao thì phạt nhẹ
			local p = soChe(cf, diem, bo) * 100 + math.abs(t[1]) / 30 + t[2] / 2.2
			-- người khác (không phải người được quay / người cố ý đứng trước máy) lấp ló sát ống kính cũng tính là chắn
			local boK = bo
			local dich = if toan then tamCoMat(m.a) + Vector3.new(0, 1, 0)
				elseif m.loai == "lung" and m.b and m.b.model.Parent then m.b.head.Position else a.head.Position
			p += chanKhung(cf, (dich - cf.Position).Magnitude, boK) * 40
			if m.loai == "quavai" and nguoiCheMat(cf.Position, m.b, a) then
				p += 100
			elseif m.loai == "lung" and nguoiCheMat(cf.Position, a, m.b) then
				p += 100
			end
			return p
		end
		local dangDung = m.ne or THU_NE[1]
		local diemHT = cham(dangDung)
		if diemHT >= 75 then
			-- đang bị che: chọn góc né tốt nhất
			local tot, totDiem = dangDung, diemHT
			for _, t in THU_NE do
				local d = cham(t)
				if d < totDiem then
					tot, totDiem = t, d
					if d < 1 then
						break
					end
				end
			end
			if tot ~= dangDung then
				-- đổi góc né lớn (> 45°) thì cắt thẳng như phim, nhỏ thì lướt máy qua
				local doi = math.abs(tot[1] - dangDung[1]) > 45 or math.abs(tot[2] - dangDung[2]) > 2.5
				m.neLuot = if doi then nil else { tu = m.neHienTai or { dangDung[1], dangDung[2] }, luc = os.clock() }
			end
			dangDung = tot
		end
		m.ne = dangDung
	end
	local ne = m.ne :: { number }
	local lech, nang = ne[1], ne[2]
	if m.neLuot then
		local k = math.clamp((os.clock() - m.neLuot.luc) / 0.35, 0, 1)
		k = 1 - (1 - k) ^ 2
		lech = m.neLuot.tu[1] + (lech - m.neLuot.tu[1]) * k
		nang = m.neLuot.tu[2] + (nang - m.neLuot.tu[2]) * k
		if k >= 1 then
			m.neLuot = nil
		end
	end
	m.neHienTai = { lech, nang }
	local cf = dungGoc(m, lech, nang)
	if not cf then
		return nil
	end
	cf = chuaKhoang(cf, m)
	return C.neVatCan(cf, if toan then tamCoMat(m.a) + Vector3.new(0, 1, 0) else a.head.Position)
end

function M.fov(m): number
	local f = FOV[m.loai] or 60
	if m.loai == "lao" then
		local k = math.clamp((os.clock() - (m.t0 or 0)) / 0.3, 0, 1)
		f = 78 - (78 - f) * k
	end
	return f
end

---------------------------------------------------------------- màn hình hiệu ứng
local gui: ScreenGui? = nil
local function manHinh(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "HieuUngPhim"
	g.IgnoreGuiInset = true
	g.ResetOnSpawn = false
	g.DisplayOrder = 6 -- dưới màn đen/tiêu đề của DaoDien (10)
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = g
	return g
end
local function khung(ten: string): Frame
	local f = Instance.new("Frame")
	f.Name = ten
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.Parent = manHinh()
	return f
end
local function kichThuoc(): Vector2
	return camera.ViewportSize
end
local function viTriManHinh(p: Vector3): Vector2?
	local v, thay = camera:WorldToViewportPoint(p)
	if not thay then
		return nil
	end
	return Vector2.new(v.X, v.Y)
end
local function suot(f: GuiObject, t: number)
	task.delay(t, function()
		f:Destroy()
	end)
end

-- tia tốc độ / VỆT TỎA quanh mép khung (kiểu kênh lớn: sau mặt nhân vật lúc cảm xúc mạnh)
-- bảng màu theo cảm xúc: mỗi bảng 3 màu xoay vòng
local BANG_TIA = {
	do_ = { Color3.fromRGB(235, 30, 30), Color3.fromRGB(255, 120, 40), Color3.new(1, 1, 1) },
	vang = { Color3.fromRGB(255, 214, 40), Color3.fromRGB(255, 140, 30), Color3.new(1, 1, 1) },
	tim = { Color3.fromRGB(170, 70, 255), Color3.fromRGB(255, 214, 40), Color3.fromRGB(255, 90, 170) },
	xanh = { Color3.new(1, 1, 1), Color3.fromRGB(90, 190, 255), Color3.fromRGB(255, 230, 90) },
}
local tocDoDen = 0
function M.tocDo(tg: number, bang: string?)
	tocDoDen = math.max(tocDoDen, os.clock() + tg)
	local cu = manHinh():FindFirstChild("TocDo")
	if cu then
		if bang and cu:GetAttribute("Bang") ~= bang then
			cu:Destroy() -- đổi cảm xúc: thay bảng màu
		else
			return
		end
	end
	local f = khung("TocDo")
	f:SetAttribute("Bang", bang or "do_")
	local mauBang = BANG_TIA[bang or "do_"] or BANG_TIA.do_
	local tia = {}
	for i = 1, 30 do
		-- mỗi tia là 4 đoạn mỏng dần: đầu ngoài (mép màn hình) to, nhọn dần vào giữa
		local l = Instance.new("Frame")
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		local mau = if i % 4 == 0 then mauBang[3] elseif i % 4 == 2 then mauBang[2] else mauBang[1]
		for k, day in { 1, 0.7, 0.42, 0.18 } do
			local d = Instance.new("Frame")
			d.BorderSizePixel = 0
			d.BackgroundColor3 = mau
			d.AnchorPoint = Vector2.new(0.5, 0.5)
			d.Size = UDim2.fromScale(0.26, day)
			d.Position = UDim2.fromScale(1 - (k - 0.5) * 0.25, 0.5)
			d.Parent = l
		end
		l.Parent = f
		tia[i] = l
	end
	task.spawn(function()
		while os.clock() < tocDoDen and f.Parent do
			local vs = kichThuoc()
			local tam = vs / 2
			local R = vs.Magnitude / 2
			for i, l in tia do
				local goc = (i / #tia) * math.pi * 2 + math.random() * 0.15
				-- vệt tỏa theo cảm xúc (có bảng màu): tia dày, đậm như video kênh lớn; tia tốc độ thường mảnh hơn
				local dai = R * (if bang then 0.3 + math.random() * 0.3 else 0.22 + math.random() * 0.3)
				local day = math.min(vs.X, vs.Y) * (if bang then 0.03 + math.random() * 0.05 else 0.014 + math.random() * 0.026)
				local dir = Vector2.new(math.cos(goc), math.sin(goc))
				local p = tam + dir * (R - dai / 2 + 4)
				l.Size = UDim2.fromOffset(dai, day)
				l.Position = UDim2.fromOffset(p.X, p.Y)
				-- trục X của tia hướng ra ngoài: đầu ngoài đậm, đầu trong mờ dần
				l.Rotation = math.deg(goc)
			end
			task.wait(0.05)
		end
		f:Destroy()
	end)
end

-- viền màn hình (đỏ khi tức/sợ, tối khi buồn)
local function vien(mau: Color3, tg: number, dam: number)
	local f = khung("Vien")
	local canh = {
		{ UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0), 90 },
		{ UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0.78), -90 },
		{ UDim2.fromScale(0.16, 1), UDim2.fromScale(0, 0), 0 },
		{ UDim2.fromScale(0.16, 1), UDim2.fromScale(0.84, 0), 180 },
	}
	local ds = {}
	for _, c in canh do
		local e = Instance.new("Frame")
		e.BorderSizePixel = 0
		e.Size = c[1]
		e.Position = c[2]
		e.BackgroundColor3 = mau
		e.BackgroundTransparency = 1
		local gd = Instance.new("UIGradient")
		gd.Rotation = c[3]
		gd.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		gd.Parent = e
		e.Parent = f
		table.insert(ds, e)
		tw(e, { BackgroundTransparency = 1 - dam }, 0.15)
	end
	task.delay(math.max(tg - 0.35, 0.1), function()
		for _, e in ds do
			tw(e, { BackgroundTransparency = 1 }, 0.35)
		end
	end)
	suot(f, tg + 0.1)
end
function M.vienDo(tg: number)
	vien(Color3.fromRGB(225, 20, 20), tg, 0.35)
end
function M.vienToi(tg: number)
	vien(Color3.fromRGB(10, 10, 30), tg, 0.45)
end

-- viền lửa hoạt hình quanh khung hình
function M.lua(tg: number)
	if manHinh():FindFirstChild("Lua") then
		return
	end
	vien(Color3.fromRGB(255, 110, 0), tg, 0.28)
	local f = khung("Lua")
	-- ngọn lửa hoạt hình dọc 4 cạnh, chóp lửa hướng vào giữa màn hình.
	-- mỗi ngọn = 3 lớp giọt nước (tròn + vuông xoay 45°): đỏ cam ngoài, cam giữa, vàng trong
	local LOP = { { 1, Color3.fromRGB(235, 70, 10) }, { 0.74, Color3.fromRGB(255, 150, 20) }, { 0.46, Color3.fromRGB(255, 235, 90) } }
	local ngon = {}
	for i = 1, 22 do
		local n = Instance.new("Frame")
		n.BackgroundTransparency = 1
		n.AnchorPoint = Vector2.new(0.5, 0.5)
		for _, l in LOP do
			local s, mau = l[1], l[2]
			local tron = Instance.new("Frame")
			tron.BorderSizePixel = 0
			tron.BackgroundColor3 = mau
			tron.AnchorPoint = Vector2.new(0.5, 0.5)
			tron.Size = UDim2.fromScale(s, 0.625 * s)
			tron.Position = UDim2.fromScale(0.5, 0.6875 + (1 - s) * 0.22)
			Instance.new("UICorner", tron).CornerRadius = UDim.new(1, 0)
			tron.Parent = n
			local chop = Instance.new("Frame")
			chop.BorderSizePixel = 0
			chop.BackgroundColor3 = mau
			chop.AnchorPoint = Vector2.new(0.5, 0.5)
			chop.Size = UDim2.fromScale(0.72 * s, 0.45 * s)
			chop.Position = UDim2.fromScale(0.5, 0.6875 + (1 - s) * 0.22 - 0.24 * s)
			chop.Rotation = 45
			chop.Parent = n
		end
		n.Parent = f
		ngon[i] = { n = n, t = math.random(), c = i + math.random() * 0.6 }
	end
	local den = os.clock() + tg
	task.spawn(function()
		while os.clock() < den and f.Parent do
			local vs = kichThuoc()
			local nho = math.min(vs.X, vs.Y)
			local con = math.clamp((den - os.clock()) / 0.3, 0, 1) * math.clamp((os.clock() - (den - tg)) / 0.15, 0, 1)
			for _, x in ngon do
				-- chia đều quanh 4 cạnh (dưới nhiều hơn, như lửa bốc lên)
				local u = (x.c / #ngon) % 1
				local p: Vector2
				local xoay: number
				if u < 0.38 then
					p = Vector2.new(u / 0.38 * vs.X, vs.Y + nho * 0.02)
					xoay = 0
				elseif u < 0.56 then
					p = Vector2.new(vs.X + nho * 0.02, vs.Y - (u - 0.38) / 0.18 * vs.Y)
					xoay = -90
				elseif u < 0.82 then
					p = Vector2.new(vs.X - (u - 0.56) / 0.26 * vs.X, -nho * 0.02)
					xoay = 180
				else
					p = Vector2.new(-nho * 0.02, (u - 0.82) / 0.18 * vs.Y)
					xoay = 90
				end
				local nhay = math.sin(os.clock() * 13 + x.t * 9)
				local co = nho * (0.13 + 0.03 * nhay + 0.04 * x.t) * con
				x.n.Size = UDim2.fromOffset(co, co * 1.6)
				-- tâm ngọn lửa lùi vào trong mép một đoạn (gốc lửa nằm sát mép, chóp hướng vào giữa)
				local vao = Vector2.new(math.sin(math.rad(xoay)), -math.cos(math.rad(xoay))) -- hướng chóp lửa (Rotation quay theo chiều kim đồng hồ)
				local tam = p + vao * co * 1.6 * 0.32
				x.n.Position = UDim2.fromOffset(tam.X, tam.Y)
				x.n.Rotation = xoay + nhay * 7
			end
			task.wait(0.04)
		end
		f:Destroy()
	end)
end

-- chớp màn hình
function M.chop(mau: Color3?, dam: number?)
	local f = khung("Chop")
	f.BackgroundColor3 = mau or Color3.new(1, 1, 1)
	f.BackgroundTransparency = 1 - (dam or 0.55)
	tw(f, { BackgroundTransparency = 1 }, 0.22)
	suot(f, 0.3)
end

-- tia nổ trắng (khi đánh, ngã, va chạm) tại vị trí một nhân vật
function M.no(p: Vector3?)
	local vs = kichThuoc()
	local s = if p then viTriManHinh(p) else nil
	s = s or vs / 2
	local f = khung("No")
	local g = Instance.new("Frame")
	g.AnchorPoint = Vector2.new(0.5, 0.5)
	g.BackgroundTransparency = 1
	g.Position = UDim2.fromOffset(s.X, s.Y)
	g.Size = UDim2.fromOffset(10, 10)
	g.Rotation = math.random(0, 40)
	g.Parent = f
	local co = math.min(vs.X, vs.Y) * 0.42
	for i = 1, 9 do
		local gai = Instance.new("Frame")
		gai.AnchorPoint = Vector2.new(0, 0.5)
		gai.Position = UDim2.fromScale(0.5, 0.5)
		gai.BorderSizePixel = 0
		gai.BackgroundColor3 = Color3.new(1, 1, 1)
		local dai = 0.35 + math.random() * 0.25
		gai.Size = UDim2.fromScale(dai, 0.13)
		gai.Rotation = i * 40 + math.random(-8, 8)
		local gd = Instance.new("UIGradient")
		gd.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0), NumberSequenceKeypoint.new(1, 1) })
		gd.Parent = gai
		local vn = Instance.new("UIStroke")
		vn.Thickness = 3
		vn.Parent = gai
		gai.Parent = g
	end
	local tam = Instance.new("Frame")
	tam.AnchorPoint = Vector2.new(0.5, 0.5)
	tam.Position = UDim2.fromScale(0.5, 0.5)
	tam.Size = UDim2.fromScale(0.42, 0.42)
	tam.BackgroundColor3 = Color3.new(1, 1, 1)
	Instance.new("UICorner", tam).CornerRadius = UDim.new(1, 0)
	tam.Parent = g
	tw(g, { Size = UDim2.fromOffset(co, co), Rotation = g.Rotation + 25 }, 0.12, Enum.EasingStyle.Back)
	task.delay(0.22, function()
		for _, x in g:GetDescendants() do
			if x:IsA("Frame") then
				tw(x, { BackgroundTransparency = 1 }, 0.2)
			elseif x:IsA("UIStroke") then
				tw(x, { Transparency = 1 }, 0.2)
			end
		end
	end)
	suot(f, 0.5)
	M.chop(Color3.new(1, 1, 1), 0.45)
	if C and C.rung then
		pcall(C.rung, 0.25, 1.1)
	end
end

-- pháo giấy rơi khắp màn hình
local MAU_PHAO = { Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 200, 40), Color3.fromRGB(60, 200, 90),
	Color3.fromRGB(60, 150, 255), Color3.fromRGB(200, 90, 255), Color3.fromRGB(255, 140, 200), Color3.new(1, 1, 1) }
function M.phaoGiay(tg: number?)
	local f = khung("PhaoGiay")
	local vs = kichThuoc()
	local den = (tg or 2) + 2.6
	for i = 1, 140 do
		task.delay(math.random() * (tg or 2) * 0.6, function()
			if not f.Parent then
				return
			end
			local p = Instance.new("Frame")
			p.BorderSizePixel = 0
			p.BackgroundColor3 = ngauNhien(MAU_PHAO)
			local co = math.min(vs.X, vs.Y) * (0.013 + math.random() * 0.014)
			p.Size = UDim2.fromOffset(co, co * 1.8)
			p.AnchorPoint = Vector2.new(0.5, 0.5)
			local x = math.random() * vs.X
			p.Position = UDim2.fromOffset(x, -20)
			p.Rotation = math.random(0, 360)
			p.Parent = f
			local tg2 = 1.6 + math.random() * 1.2
			tw(p, { Position = UDim2.fromOffset(x + math.random(-160, 160), vs.Y + 30), Rotation = p.Rotation + math.random(-540, 540) },
				tg2, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		end)
	end
	suot(f, den)
end

-- tim bay lên quanh màn hình
function M.tim(tg: number?)
	local f = khung("Tim")
	local vs = kichThuoc()
	for i = 1, 14 do
		task.delay(i * 0.08, function()
			if not f.Parent then
				return
			end
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Text = "❤"
			t.TextScaled = true
			t.TextColor3 = Color3.fromRGB(255, 50, 90)
			t.AnchorPoint = Vector2.new(0.5, 0.5)
			local x = if math.random() < 0.5 then math.random() * vs.X * 0.28 else vs.X - math.random() * vs.X * 0.28
			local y = math.random() * vs.Y
			t.Position = UDim2.fromOffset(x, y)
			t.Size = UDim2.fromOffset(10, 10)
			local s = Instance.new("UIStroke")
			s.Color = Color3.new(1, 1, 1)
			s.Thickness = 3
			s.Parent = t
			t.Parent = f
			local co = 50 + math.random() * 60
			tw(t, { Size = UDim2.fromOffset(co, co) }, 0.25, Enum.EasingStyle.Back)
			tw(t, { Position = UDim2.fromOffset(x, y - 60) }, (tg or 1.6))
		end)
	end
	suot(f, (tg or 1.6) + 0.4)
end

-- chữ lớn trên đầu nhân vật: "!!!", "???", "HA HA"...
function M.dauDau(a, chu: string, mau: Color3, tg: number?)
	if not a or not a.head or not a.head.Parent then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(10, 10)
	bb.StudsOffsetWorldSpace = Vector3.new(1.1, 2.3, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = chu
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = mau
	t.Rotation = math.random(-14, 14)
	local s = Instance.new("UIStroke")
	s.Thickness = 5
	s.Parent = t
	t.Parent = bb
	bb.Parent = a.head
	tw(bb, { Size = UDim2.fromOffset(190, 110) }, 0.22, Enum.EasingStyle.Back)
	task.spawn(function()
		local den = os.clock() + (tg or 1.4)
		while os.clock() < den and bb.Parent do
			t.Rotation = math.random(-14, 14)
			task.wait(0.08)
		end
		tw(t, { TextTransparency = 1 }, 0.25)
		tw(s, { Transparency = 1 }, 0.25)
		task.wait(0.3)
		bb:Destroy()
	end)
end

-- mũi tên vàng nhấp nhô chỉ vào một nhân vật
function M.muiTen(b, tg: number?)
	if not b or not b.head or not b.head.Parent then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(90, 130)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	local than = Instance.new("Frame")
	than.AnchorPoint = Vector2.new(0.5, 0)
	than.Position = UDim2.fromScale(0.5, 0)
	than.Size = UDim2.fromScale(0.36, 0.55)
	than.BackgroundColor3 = Color3.fromRGB(255, 220, 30)
	than.BorderSizePixel = 0
	local s1 = Instance.new("UIStroke")
	s1.Thickness = 4
	s1.Parent = than
	than.Parent = bb
	local dau = Instance.new("TextLabel")
	dau.BackgroundTransparency = 1
	dau.AnchorPoint = Vector2.new(0.5, 1)
	dau.Position = UDim2.fromScale(0.5, 1.02)
	dau.Size = UDim2.fromScale(1.1, 0.58)
	dau.Text = "▼"
	dau.TextScaled = true
	dau.TextColor3 = Color3.fromRGB(255, 220, 30)
	local s2 = Instance.new("UIStroke")
	s2.Thickness = 4
	s2.Parent = dau
	dau.Parent = bb
	bb.Parent = b.head
	task.spawn(function()
		local den = os.clock() + (tg or 2)
		while os.clock() < den and bb.Parent do
			bb.StudsOffsetWorldSpace = Vector3.new(0, 4.2 + math.abs(math.sin(os.clock() * 7)) * 0.7, 0)
			RunService.RenderStepped:Wait()
		end
		bb:Destroy()
	end)
end

---------------------------------------------------------------- màu phim
local mauRuc: ColorCorrectionEffect? = nil
local sangRuc: BloomEffect? = nil
local nenMo: DepthOfFieldEffect? = nil
local hienTai: any = nil
-- LÀM MỜ HẬU CẢNH như video kênh lớn: máy cận thì nền nhòe, nhân vật nổi bật; toàn cảnh thì nét hết
local CAN = { sat = true, lao = true, can2 = true, quavai = true, thap = true, nghieng = true, tren = true, trung = true, doi = true }
local function capNhatNenMo()
	local d = nenMo
	if not d then
		return
	end
	local m = hienTai
	local a = m and m.a
	if not (a and a.head and a.head.Parent) then
		d.FarIntensity = 0
		return
	end
	if m.loai == "lung" and m.b and m.b.head and m.b.head.Parent then
		a = m.b
	end
	local kc = (camera.CFrame.Position - a.head.Position).Magnitude
	d.FocusDistance = kc
	d.InFocusRadius = math.clamp(kc * 0.25, 2, 10)
	local muc = if m.loai == "lung" then 0.12 elseif CAN[m.loai] then (if kc < 9 then 0.75 elseif kc < 16 then 0.5 else 0.2) else 0.06
	d.FarIntensity += (muc - d.FarIntensity) * 0.2
end
function M.batDau()
	manHinh()
	if not nenMo then
		local d = Instance.new("DepthOfFieldEffect")
		d.Name = "NenMo"
		d.NearIntensity = 0
		d.FarIntensity = 0
		d.Parent = Lighting
		nenMo = d
		RunService.RenderStepped:Connect(function()
			pcall(capNhatNenMo)
		end)
	end
	if not mauRuc then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "MauRuc"
		cc.Parent = Lighting
		mauRuc = cc
		local bl = Instance.new("BloomEffect")
		bl.Name = "SangRuc"
		bl.Intensity = 0.35
		bl.Size = 28
		bl.Threshold = 1.35
		bl.Parent = Lighting
		sangRuc = bl
	end
	M.vaoCanh()
end
-- gọi sau khi DaoDien đặt giờ/thời tiết của bối cảnh
function M.vaoCanh()
	-- đếm cảnh trước (cả khi không có màu phim, vd storyboard) để chọn góc giống hệt lúc quay
	M._lanCanh = (M._lanCanh or 0) + 1
	M._moCanh = true -- cảnh mới: mở bằng toàn cảnh
	if not mauRuc then
		return
	end
	local dem = Lighting.ClockTime < 6 or Lighting.ClockTime > 19
	-- màu rực như video kênh lớn (cỏ xanh chói, trời xanh đậm, áo quần nổi bật)
	mauRuc.Saturation = if dem then 0.2 else 0.5
	mauRuc.Contrast = if dem then 0.08 else 0.16
	mauRuc.Brightness = if dem then 0 else 0.04
	mauRuc.TintColor = Color3.new(1, 1, 1)
end
local function nhuom(mau: Color3, tg: number)
	if not mauRuc then
		return
	end
	local cc = mauRuc :: ColorCorrectionEffect
	tw(cc, { TintColor = mau }, 0.15)
	task.delay(tg, function()
		tw(cc, { TintColor = Color3.new(1, 1, 1) }, 0.4)
	end)
end

---------------------------------------------------------------- đạo diễn tự động
-- (hienTai khai báo ở phần màu phim: làm mờ hậu cảnh cần biết máy đang quay ai)
local truoc: any = nil
local lanCat = 0
local soCanCanh = 0
local token = 0
local goiY: any = nil -- gợi ý từ dòng Camera: của kịch bản
local nguoiNoiTruoc: any = nil

-- QUY TẮC 180 ĐỘ: hai người đang đối thoại thì máy luôn ở cùng một phía trục nối hai người
-- -> người A luôn nhìn sang phải màn hình, người B luôn nhìn sang trái, khán giả không bị rối hướng.
local phiaTruc: { [string]: number } = {}
local KHONG_TRUC = { toan = true, toanthap = true, sau = true, truoc = true, tren = true, ben = true }
local function khoaCap(a, b): (string, any, any)
	local ta, tb = tostring(a.ten or a.model.Name), tostring(b.ten or b.model.Name)
	local canh = tostring(M._lanCanh or 0) .. ":" -- sang bối cảnh mới thì được chọn lại phía trục
	if ta < tb then
		return canh .. ta .. "|" .. tb, a, b
	end
	return canh .. tb .. "|" .. ta, b, a
end
local function phiaCuaMay(cf: CFrame, p1: Vector3, p2: Vector3): number
	local truc = phang(p2 - p1)
	local toi = phang(cf.Position - p1)
	local x = truc.X * toi.Z - truc.Z * toi.X
	return if x >= 0 then 1 else -1
end
local function giuTruc(m)
	local a, b = m.a, m.b
	if KHONG_TRUC[m.loai] or not a or not b or not a.model.Parent or not b.model.Parent then
		return
	end
	local khoa, p, q = khoaCap(a, b)
	local p1, p2 = p.root.Position, q.root.Position
	local can = phiaTruc[khoa]
	local tot = nil
	for _, ben in { m.ben, -m.ben } do
		m.ben = ben
		local ok, cf = pcall(dungGoc, m, 0, 0)
		if ok and cf then
			local phia = phiaCuaMay(cf, p1, p2)
			if can == nil then
				phiaTruc[khoa] = phia -- lần đầu quay cặp này: chốt phía trục
				return
			end
			if phia == can then
				return
			end
			tot = tot or ben
		end
	end
	if tot then
		m.ben = tot
	end
end

local function cat(m)
	m.kieu = "da"
	m.truc = true
	m.t0 = os.clock()
	m.ben = m.ben or (if RNG:NextNumber() < 0.5 then 1 else -1)
	-- tránh hai cảnh liền giống hệt nhau
	if hienTai and hienTai.loai == m.loai and hienTai.a == m.a then
		m.ben = -(hienTai.ben or 1)
	end
	giuTruc(m)
	print(string.format("[GOC] %s | %s | %s", tostring(m.loai), if m.a then tostring(m.a.ten or m.a.model.Name) else "-",
		if m.b then tostring(m.b.ten or m.b.model.Name) else "-"))
	truoc = hienTai
	hienTai = m
	lanCat = os.clock()
	if m.loai == "toan" or m.loai == "toanthap" then
		soCanCanh = 0
	else
		soCanCanh += 1
	end
	C.datCamTam(m)
end

local function chon(ds: { string }, a, b): string
	local hop = {}
	for _, l in ds do
		if (l == "quavai" or l == "doi") and not b then
			continue
		end
		if hienTai and hienTai.a == a and hienTai.loai == l then
			continue
		end
		table.insert(hop, l)
	end
	if #hop == 0 then
		return (ds[1] == "quavai" or ds[1] == "doi") and "can2" or ds[1]
	end
	return ngauNhien(hop)
end

-- bảng nhận biết hành động -> góc máy + hiệu ứng
local DI = { "chay", "phong", "lao toi", "lao den", "duoi", "tang toc", "dua xe", "lai xe", "lai toi", "di toi", "di den",
	"di ve", "bo chay", "chay tron", "lang lach", "quay dau xe", "lui xe" }
local NHANH = { "chay", "phong", "lao toi", "lao den", "duoi", "tang toc", "dua xe", "bo chay", "chay tron", "lang lach" }
local DANH = { "dam", "dap", "danh", "da ", "tat", "cu dau", "dau vat", "va vao", "dam sam", "xo ", "day ", "nem", "ban " }
local NGA = { "nga", "te ", "te nhao", "vap", "ngat", "truot chan", "lan ra", "bat ngua", "roi " }
local MUNG = { "an mung", "vui mung", "nhay cang", "tung ho", "vo tay", "chien thang", "reo ho", "nhay mua", "cheer", "tha tim",
	"nhay len", "vui suong", "hu het" }
local GIAN = { "tuc gian", "gian du", "dam tay", "gao", "het len", "dam chan", "nghien rang", "noi gian", "mat tuc gian", "hut hoi" }
local SOC = { "ngac nhien", "giat minh", "hoang hot", "soc", "so hai", "run so", "hoang so", "tron mat", "ho hoang", "kinh ngac",
	"mat ngac nhien", "mat so hai", "phanh gap", "phanh kit", "thang gap" }
local HOI = { "gai dau", "boi roi", "ngo ngac", "khong hieu", "thac mac", "nghi ngo", "nhun vai", "lac dau" }
local CHI = { "chi tay", "chi vao", "chi ve" }
local BUON = { "khoc", "buon", "that vong", "cui dau", "om mat", "ngoi khoc" }
local CUOI = { "cuoi", "che gieu", "cuoi lon", "lan ra cuoi", "cuoi pha len" }
local NHIN = { "nhin", "quay sang", "quay ve phia" }

local function phanLoaiHanhDong(k: string): string
	if coChu(k, MUNG) then
		return "mung"
	elseif coChu(k, GIAN) then
		return "gian"
	elseif coChu(k, SOC) then
		return "soc"
	elseif coChu(k, DANH) then
		return "danh"
	elseif coChu(k, NGA) then
		return "nga"
	elseif coChu(k, DI) then
		return if coChu(k, NHANH) then "nhanh" else "di"
	elseif coChu(k, HOI) then
		return "hoi"
	elseif coChu(k, CHI) then
		return "chi"
	elseif coChu(k, BUON) then
		return "buon"
	elseif coChu(k, CUOI) then
		return "cuoi"
	elseif coChu(k, NHIN) then
		return "nhin"
	end
	return "khac"
end

-- biểu cảm anime mới (vd "giandien", "cuoigian") dùng góc máy + hiệu ứng của biểu cảm gốc
local function gocCx(cx: string?): string?
	if not cx then
		return nil
	end
	local ms = (script.Parent :: Instance):FindFirstChild("KhuonMat")
	local ok, KM = pcall(require, ms :: ModuleScript)
	if ok and type(KM) == "table" and KM.goc then
		return KM.goc(cx)
	end
	return cx
end

local GOC_THEO = {
	gian = { "lao", "thap", "nghieng" }, soc = { "lao", "sat" }, mung = { "thap", "trung", "sat" },
	danh = { "doi", "thap", "trung", "lung" }, nga = { "thap", "trung" }, nhanh = { "sau", "truoc", "ben", "toanthap" },
	di = { "truoc", "sau", "lung", "ben", "trung" }, hoi = { "sat", "can2" }, chi = { "lung", "quavai", "doi", "trung" },
	buon = { "tren", "sat" }, cuoi = { "sat", "thap", "nghieng" }, nhin = { "lung", "quavai", "doi", "can2" },
	khac = { "trung", "can2", "thap", "nghieng" },
	-- cảm xúc lời thoại
	tucgian = { "lao", "thap", "nghieng" }, ngacnhien = { "lao", "sat" }, sohai = { "lao", "sat", "tren" },
	vui = { "thap", "can2", "sat" }, buonthoai = { "tren", "sat" }, khoc = { "tren", "sat" }, nhamhiem = { "nghieng", "thap" },
	tim = { "sat", "can2" }, thoai = { "can2", "quavai", "lung", "sat", "quavai", "can2", "thap", "doi" },
}

local function hieuUngHanhDong(loai: string, a, b)
	if loai == "nhanh" then
		M.tocDo(1.8)
	elseif loai == "gian" then
		M.lua(1.8)
		nhuom(Color3.fromRGB(255, 215, 200), 1.6)
	elseif loai == "soc" then
		M.dauDau(a, "!!!", Color3.fromRGB(255, 225, 40))
		M.tocDo(0.6)
	elseif loai == "danh" then
		task.delay(0.35, function()
			M.no(if b then b.head.Position else (a.head.Position + huongMat(a) * 2))
		end)
	elseif loai == "nga" then
		task.delay(0.4, function()
			M.no(a.root.Position)
			M.dauDau(a, "!!", Color3.fromRGB(255, 225, 40), 1)
		end)
	elseif loai == "mung" then
		M.phaoGiay(1.8)
	elseif loai == "hoi" then
		M.dauDau(a, "???", Color3.fromRGB(255, 170, 40), 1.6)
	elseif loai == "chi" then
		if b then
			M.muiTen(b, 2)
		end
	elseif loai == "buon" then
		M.vienToi(2)
	end
end

-- cảm xúc lời thoại -> vệt tỏa màu sau nhân vật (chỉ khi máy đang cận, như kênh lớn)
local TIA_CX = { vui = "vang", cuoi = "vang", mung = "vang", tim = "tim", quyettam = "tim", tuman = "tim",
	nhamhiem = "tim", ngacnhien = "xanh", sohai = "xanh", tucgian = "do_" }
local function hieuUngThoai(cx: string?, a)
	local cxRieng = cx
	cx = gocCx(cx)
	local bang = TIA_CX[cx or ""] or TIA_CX[cxRieng or ""]
	if bang and hienTai and CAN[hienTai.loai] and RNG:NextNumber() < 0.7 then
		M.tocDo(1.1, bang)
	end
	if cx == "tucgian" then
		M.lua(1.6)
		nhuom(Color3.fromRGB(255, 215, 200), 1.4)
	elseif cx == "ngacnhien" then
		M.dauDau(a, "!!!", Color3.fromRGB(255, 225, 40))
		M.tocDo(0.5, "xanh")
	elseif cx == "sohai" then
		M.dauDau(a, "!!!", Color3.fromRGB(255, 225, 40))
		M.vienDo(1.2)
	elseif cx == "tim" then
		M.tim(1.6)
	elseif cx == "khoc" or cx == "buon" then
		M.vienToi(1.8)
	end
end

-- phân tích "Camera: ..." thành gợi ý { a, loai?, giu }
local LENH_GOC = {
	{ "^sat mat (.+)$", "sat" }, { "^sat (.+)$", "sat" }, { "^goc thap (.+)$", "thap" }, { "^thap (.+)$", "thap" },
	{ "^qua vai (.+)$", "quavai" }, { "^nghieng (.+)$", "nghieng" }, { "^lao vao (.+)$", "lao" }, { "^zoom (.+)$", "lao" },
	{ "^sau lung (.+)$", "sau" }, { "^duoi theo (.+)$", "sau" }, { "^truoc mat (.+)$", "truoc" }, { "^ben canh (.+)$", "ben" },
	{ "^tren cao (.+)$", "tren" }, { "^trung (.+)$", "trung" }, { "^ca nguoi (.+)$", "trung" },
	{ "^hai nguoi (.+)$", "doi" }, { "^doi thoai (.+)$", "doi" }, { "^nhin theo (.+)$", "lung" }, { "^sau vai (.+)$", "lung" },
}
local function docCamera(k: string): any
	for _, x in LENH_GOC do
		local r = k:match(x[1])
		if r then
			local b = C.dienVien[r]
			if b then
				return { a = b, loai = x[2], giu = true }
			end
		end
	end
	local r = k:match("^can canh (.+)$") or k:match("^can (.+)$")
	if r and C.dienVien[r] then
		return { a = C.dienVien[r], kieuGoc = "can" }
	end
	r = k:match("^theo (.+)$")
	if r and C.dienVien[r] then
		return { a = C.dienVien[r], kieuGoc = "theo" }
	end
	if k == "toan canh thap" then
		return { loai = "toanthap", giu = true }
	end
	if k:match("^toan") then
		return { loai = "toan" }
	end
	return nil
end

-- lệnh camera riêng của DienAnh (chạy cả khi đạo diễn tắt)
function M.lenhCamera(k: string): boolean
	if k:match("^nhip") then
		M.nhip = if k:match("nhanh") then 1.15 elseif k:match("cham") then 2.6 else 1.6
		return true
	end
	if k:match("^dao dien tat") or k:match("^tat dao dien") then
		M.bat = false
		C.datCamTam(nil)
		return true
	end
	if k:match("^dao dien bat") or k:match("^bat dao dien") then
		M.bat = true
		return true
	end
	if k:match("tuong") then
		-- cảnh vách đá của DaoDien: trả camera cho DaoDien, giữ qua nhóm lệnh kế tiếp
		C.datCamTam(nil)
		goiY = nil
		M._giuCoSo = true
		return false
	end
	local g = docCamera(k)
	if g and g.loai and (g.a or g.loai == "toanthap") then
		-- góc máy đặc biệt viết thẳng trong kịch bản: cắt ngay
		local loaiG = g.loai
		local bG = if loaiG == "quavai" or loaiG == "doi" or loaiG == "lung" then canNhat(g.a) else nil
		if loaiG == "doi" and not bG then
			loaiG = "trung"
		end
		cat({ loai = loaiG, a = g.a, b = bG })
		return true
	end
	return false
end

function M.daXuLy(l): boolean
	return l._daGoiY == true
end

-- gọi trước khi DaoDien chạy một nhóm lệnh; trả true nếu đạo diễn đã lo camera
function M.nhom(g: { any }): boolean
	if not M.bat or C.camKhoa() then
		return false
	end
	token += 1
	local toi = token
	RNG = Random.new(((g[1] and g[1].dong) or 0) * 7919 + 17)
	local noi, hd
	for _, l in g do
		if l.loai == "camera" then
			local gy = docCamera(C.khongDau(l.noiDung))
			if gy then
				goiY = gy
				l._daGoiY = true
			end
		elseif l.loai == "thoai" and not noi then
			noi = l
		elseif l.loai == "hanhdong" and not hd then
			hd = l
		end
	end
	if not noi and not hd then
		-- chỉ có Camera:/Chờ:/tiêu đề: giữ cảnh, gợi ý dùng cho nhóm sau
		if goiY and g[1] and g[1].loai == "cho" then
			local gy = goiY
			goiY = nil
			cat({ loai = gy.loai or (if gy.a then "can2" else "toan"), a = gy.a })
		end
		return true
	end
	local a = if noi then noi.ai else hd.ai
	if M._giuCoSo then
		M._giuCoSo = false
		return true
	end
	local gy = goiY
	goiY = nil
	local k = if hd then C.khongDau(hd.noiDung) else ""
	local loaiHD = if hd then phanLoaiHanhDong(k) else nil
	local b: any = nil
	if hd then
		b = nguoiTrongCau(k, hd.ai)
	end
	-- người nghe khi đang thoại
	local nghe: any = nil
	if noi then
		nghe = if nguoiNoiTruoc and nguoiNoiTruoc ~= a and nguoiNoiTruoc.model.Parent then nguoiNoiTruoc else canNhat(a)
		nguoiNoiTruoc = a
	end
	-- nhiều người cùng làm (dòng +): toàn cảnh
	local soNguoi = {}
	for _, l in g do
		if l.ai then
			soNguoi[l.ai] = true
		end
	end
	local dem = 0
	for _ in soNguoi do
		dem += 1
	end

	local ds: { string }
	local chuThe = a
	if gy and gy.a and gy.a ~= a then
		-- kịch bản muốn quay người khác (cảnh phản ứng)
		chuThe = gy.a
		ds = { "can2", "sat", "quavai" }
		b = a
	elseif gy and gy.loai then
		ds = { gy.loai }
	elseif M._moCanh then
		ds = { "toan", "toanthap" }
	elseif dem >= 3 then
		ds = { "toan", "toanthap", "trung" }
	elseif soCanCanh >= 6 and RNG:NextNumber() < 0.6 then
		ds = { "toanthap", "toan", "trung" }
	elseif noi then
		ds = GOC_THEO[gocCx(noi.cx) or ""] or GOC_THEO.thoai
		if loaiHD and loaiHD ~= "khac" and loaiHD ~= "nhin" then
			ds = GOC_THEO[loaiHD]
		end
		b = b or nghe
	elseif loaiHD then
		ds = GOC_THEO[loaiHD]
	else
		ds = GOC_THEO.khac
	end
	if gy and gy.kieuGoc == "theo" and not (gy.loai) then
		ds = GOC_THEO.di
	end
	M._moCanh = false
	local loai = chon(ds, chuThe, b)
	local m = { loai = loai, a = chuThe, b = if loai == "quavai" then (b or canNhat(chuThe)) else b, noi = noi ~= nil and chuThe == a }
	-- cùng người, vừa cắt chưa tới 0,5 giây và góc vẫn hợp: giữ nguyên, khỏi cắt chớp nhoáng
	local vuaCat = hienTai and hienTai.a == chuThe and os.clock() - lanCat < 0.5 and table.find(ds, hienTai.loai)
	if not vuaCat then
		cat(m)
	else
		hienTai.noi = m.noi
	end
	-- storyboard (dàn cảnh trong Edit): chỉ chọn góc máy, không hiệu ứng 2D, không tự đổi góc theo nhịp
	if M.chiDanCanh then
		return true
	end
	-- hiệu ứng 2D
	if noi then
		hieuUngThoai(noi.cx, a)
	end
	if hd and loaiHD then
		hieuUngHanhDong(loaiHD, hd.ai, b)
		if loaiHD == "nhanh" then
			-- tia tốc độ kéo dài suốt lúc nhân vật còn đang chạy/phóng
			task.spawn(function()
				while token == toi do
					M.tocDo(0.6)
					task.wait(0.4)
				end
			end)
		end
	end
	-- trong lúc nhóm này còn chạy: đổi góc liên tục theo nhịp
	if gy and gy.giu then
		return true
	end
	task.spawn(function()
		local lan = 0
		while true do
			task.wait(M.nhip * (0.75 + math.random() * 0.5))
			if token ~= toi or not M.bat or C.camKhoa() then
				return
			end
			lan += 1
			local moi: any
			if noi and nghe and lan % 2 == 1 then
				-- cảnh phản ứng của người nghe (qua vai người nói hoặc cận mặt)
				local l2 = chon({ "quavai", "lung", "can2", "sat" }, nghe, a)
				moi = { loai = l2, a = nghe, b = a }
			elseif loaiHD == "nhanh" or loaiHD == "di" then
				moi = { loai = chon(GOC_THEO[loaiHD], a, b), a = a, b = b }
			else
				local nguon = if noi then (GOC_THEO[gocCx(noi.cx) or ""] or GOC_THEO.thoai) else (GOC_THEO[loaiHD or "khac"] or GOC_THEO.khac)
				-- sau cảnh "lao" thì không lao tiếp
				local bo = {}
				for _, x in nguon do
					if x ~= "lao" then
						table.insert(bo, x)
					end
				end
				if #bo == 0 then
					bo = { "can2", "thap" }
				end
				moi = { loai = chon(bo, chuThe, b or nghe), a = chuThe, b = b or nghe, noi = noi ~= nil and chuThe == a }
			end
			if (moi.loai == "quavai" or moi.loai == "doi") and not moi.b then
				moi.loai = "can2"
			end
			cat(moi)
		end
	end)
	return true
end

function M.khoiTao(ctx)
	C = ctx
end

return M
