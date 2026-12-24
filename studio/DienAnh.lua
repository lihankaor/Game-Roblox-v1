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
local hienTai: any = nil -- cảnh máy đang quay (đạo diễn tự động)
-- trạng thái hiệu ứng dựng phim (C1 đứng hình, C4 vụt, C10 chia đôi, C11 hồi tưởng)
local hieu: any = { dongBang = nil, vutRa = -99, vutVao = -99, vutCho = false, vutHuong = 1, chiaDoi = nil, hoiTuong = false }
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
local FOV = { sat = 62, can2 = 64, thap = 68, nghieng = 64, trung = 66, quavai = 38, lao = 52, laotrung = 56, laothan = 62, laotren = 58, laocheo = 52, sau = 68, truoc = 66,
	ben = 62, toan = 60, toanthap = 64, tren = 62, doi = 60, lung = 32, pov = 40, quavaicao = 48, vaisat = 52, vaitren = 56, lungrong = 50, dayvai = 58,
	trung34 = 50, trungdoi = 55, trungnghieng = 52, trungvong = 50, nhom3 = 60, trungday = 50, cantay = 42, povtay = 62, cannghieng = 68, cannghiengthap = 68, canngucrong = 68,
	cando = 45, candothap = 50, dacta = 40, satdat = 44, satdatrong = 72, quavat = 50, phanung = 60,
	liangang = 50, liadoc = 55, nghiengdan = 55, keora = 60, liavut = 50, dollyzoom = 60, thangtren = 50, thanlenmat = 50, caulen = 60, truotngang = 55, xoayvong = 55,
	camtay = 64, toanbay = 60, zoommat = 62 }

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
local function timVatTruoc(a, f: Vector3, sc: number): BasePart?
	local r = a.root.Position
	local dat = r.Y - (a.caoGoc or 3)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local bo = {}
	for _, x in C.danhSach do
		table.insert(bo, x.model)
	end
	op.FilterDescendantsInstances = bo
	local tot, totDiem = nil, -math.huge
	-- D9 (2026-12-24): ưu tiên vật người dựng map đánh dấu TienCanh (thuộc tính true trên khối hoặc model cha),
	-- rồi tới vật tên bụi / cây / thùng / hàng rào...; bỏ tường mỏng, cột mảnh (che khung xấu)
	local function laTienCanh(p: BasePart): (boolean, boolean)
		local x: Instance? = p
		local tenHop = false
		while x and x ~= workspace do
			if x:GetAttribute("TienCanh") == true then
				return true, true
			end
			local t = C.khongDau(x.Name)
			for _, w in { "bui", "cay", "la", "thung", "hop", "rao", "da", "bush", "tree", "leaf", "crate", "box", "barrel", "fence", "rock", "plant", "hay", "rom" } do
				if t == w or t:find("^" .. w .. "[%s_%d]") or t:find("[%s_]" .. w .. "$") then
					tenHop = true
				end
			end
			x = x.Parent
		end
		return false, tenHop
	end
	for _, p in workspace:GetPartBoundsInRadius(r, 12 * sc, op) do
		local lon = math.max(p.Size.X, p.Size.Y, p.Size.Z)
		local mong = math.min(p.Size.X, p.Size.Y, p.Size.Z)
		local dinh = p.Position.Y + p.Size.Y / 2
		local v = phang(p.Position - r)
		local kc = v.Magnitude
		local danhDau, tenHop = laTienCanh(p)
		-- tường mỏng (dày < 0,6, dài > 5) và cột mảnh (ngang < 1, cao gấp 4 ngang) không làm tiền cảnh trừ khi được đánh dấu
		local xau = not danhDau and ((mong < 0.6 and lon > 5) or (math.max(p.Size.X, p.Size.Z) < 1 and p.Size.Y > 4 * math.max(p.Size.X, p.Size.Z)))
		if not xau and p.Transparency < 0.5 and lon >= 1.5 and lon <= 14 and dinh > dat + 0.8 and kc >= 4 * sc and kc <= 12 * sc then
			local doi = v.Unit:Dot(f)
			if doi > 0.35 then
				local diem = doi - math.abs(kc - 6 * sc) * 0.08 + (if danhDau then 5 elseif tenHop then 0.6 else 0)
				if diem > totDiem then
					tot, totDiem = p, diem
				end
			end
		end
	end
	return tot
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

-- TOÀN CẢNH THẤP "dồn máy" (2026-12-24 theo ý user): có người kia (b) đứng gần nhân vật chính (a) thì
-- mở bằng nửa lưng b sát đất ở tiền cảnh, máy lướt qua vai b dồn tới mặt a -> a là trọng tâm
-- GÓC SAU LƯNG (2026-12-24, ảnh mẫu user duyệt kiểu 1-5-6-7): người nghe (b) ở tiền cảnh, máy sau lưng b
-- { lùi sau đầu b, dạt ngang (âm = b nằm bên PHẢI khung như ảnh mẫu), nâng so với đầu b, ngắm cao so với giữa người a,
--   xoay ngang về phía b (độ), [đẩy vào: bớt lùi], [đẩy vào: dạt thêm lúc đầu] } — đơn vị stud ở đầu cỡ thường (nhân s)
local SAU_LUNG = {
	vaisat = { 2.0, -3.6, -0.5, -0.7, 18 }, -- qua vai sát nhìn xuống: gáy + vai chiếm nửa khung, a ở 1/3 bên kia
	vaitren = { 2.2, -3.2, 1.6, -0.9, 18 }, -- trên vai nhìn xuống dốc: thấy đỉnh đầu b, a nhỏ bé bên dưới
	lungrong = { 6.0, -6.0, -0.8, 0.3, 10 }, -- sau lưng rộng: cả hai người toàn thân
	dayvai = { 6.5, -3.6, -0.6, -0.5, 18, 4.5, -3.0 }, -- đẩy vào sau lưng: từ rộng trượt vào sát vai
}
local DAY_LAU = 2.4 -- giây máy đẩy vào sau lưng
-- TRUNG CẢNH (2026-12-24, user duyệt 6 kiểu mới; "trung" cũ giữ nguyên). Đơn vị theo người cao thường
-- (giữa đầu cao 4,6 stud so với đất), nhân sc = độ cao đầu thật / 4,6
local HAI_NGUOI = { doi = true, trungdoi = true }
-- CẬN TAY -> TRUNG (2026-12-24, user duyệt cách A và D): giữ khung tay chừng ấy giây rồi CẮT sang trung cảnh ngang ngực
--  cantay: máy sát trước bàn tay, hơi cao nhìn xuống (mặt bị cắt mép trên)
--  povtay: máy ở ngay mắt nhân vật nhìn xuống hai tay (góc nhìn thứ nhất)
local TAY_LAU = { cantay = 1.3, povtay = 1.5 }
-- CẬN NGỰC ỐNG KÍNH RỘNG (2026-12-24, ảnh mẫu cười gập người): máy gần (4,6 stud) ngang ngực, FOV 68, khung từ hông lên
-- { cao máy, điểm ngắm (so với đất, đơn vị người thường), nghiêng khung (độ) }
-- GÓC ĐỨNG YÊN MỚI (2026-12-24, user duyệt A1 A1b A2 A3 A3b A4 A5 A5b)
--  cando / candothap: cận đồ vật (thư mục DoVat theo TenViet, hoặc TrungVang); bản thấp thấy chủ nhân phía sau
--  dacta: đặc tả mặt · satdat / satdatrong: sát đất ngước · quavat: qua vật tiền cảnh (tự tìm bụi/cây/thùng trước mặt)
--  phanung: phản ứng người đứng xem (tự cắt sau hành động mạnh, lần lượt 2 người xem)
local GOC_THANG = { cando = true, candothap = true, quavat = true } -- dựng thẳng, không né vật chắn (vật ở tiền cảnh là cố ý)
local PHAN_UNG_SAU = { nga = true, danh = true, mung = true, soc = true, gian = true }
local function hopVat(v: Instance): (Vector3?, number)
	if v:IsA("BasePart") then
		return v.Position, math.max(v.Size.X, v.Size.Y, v.Size.Z) / 2
	elseif v:IsA("Model") then
		local cf, sz = v:GetBoundingBox()
		return cf.Position, math.max(sz.X, sz.Y, sz.Z) / 2
	end
	local p = v:FindFirstChildWhichIsA("BasePart", true)
	if p then
		return p.Position, math.max(p.Size.X, p.Size.Y, p.Size.Z) / 2
	end
	return nil, 1
end
local function timDoVat(ten: string): Instance?
	local k = C.khongDau(ten)
	for _, o in workspace:GetDescendants() do
		if o.Name == "DoVat" then
			for _, v in o:GetChildren() do
				if C.khongDau(v:GetAttribute("TenViet") or v.Name) == k then
					return v
				end
			end
		end
	end
	if k == "trung" or k == "trung vang" then
		return workspace:FindFirstChild("TrungVang", true)
	end
	return nil
end
-- D10 (2026-12-24): nhân vật MÔ HÌNH 3D liền khối (thân Roblox ẩn, lưới MoHinh3D_Luoi gắn vào hông):
-- tâm mặt lấy theo đỉnh lưới thật (đầu to / lệch tâm), không theo khối Head chuẩn đã bị ẩn
local function luoiMoHinh(a): BasePart?
	local l = a.model:FindFirstChild("MoHinh3D_Luoi", true)
	if l and l:IsA("BasePart") and l.Transparency < 1 then
		return l
	end
	return nil
end
local function diemDau(a): Vector3
	local l = luoiMoHinh(a)
	if l then
		local cf, sz = l.CFrame, l.Size
		local cao = math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z
		local dinh = cf.Position.Y + cao / 2
		return Vector3.new(a.head.Position.X, dinh - math.clamp(cao * 0.14, 0.5, 2.5), a.head.Position.Z)
	end
	return a.head.Position
end
local CAN_RONG = { cannghieng = { 3.7, 4.2, 12 }, cannghiengthap = { 2.5, 4.5, 12 }, canngucrong = { 3.7, 4.2, 0 } }
-- điểm giữa bàn tay đang làm việc (tay nào chìa ra trước / cao hơn); mô hình 3D liền khối: trước ngực
local function banTay(a): Vector3
	local r, f = a.root.Position, huongMat(a)
	local luoi = luoiMoHinh(a)
	if luoi then
		-- tượng liền khối không cử động tay: lấy trước ngực mô hình
		local sz = luoi.Size
		return r + f * (math.min(sz.X, sz.Z) * 0.5 + 0.3) + Vector3.new(0, 0.5, 0)
	end
	local ds = {}
	for _, ten in { "RightHand", "LeftHand" } do
		local p = a.model:FindFirstChild(ten)
		if p and p:IsA("BasePart") then
			table.insert(ds, p.Position)
		end
	end
	if #ds == 0 then
		for _, ten in { "Right Arm", "Left Arm" } do
			local p = a.model:FindFirstChild(ten)
			if p and p:IsA("BasePart") then
				table.insert(ds, (p.CFrame * CFrame.new(0, -p.Size.Y * 0.4, 0)).Position)
			end
		end
	end
	if #ds == 0 then
		return r + f * 1.2 + Vector3.new(0, 0.3, 0)
	end
	local function diem(p: Vector3): number
		return (p - r):Dot(f) + (p.Y - r.Y) * 0.5
	end
	table.sort(ds, function(x, y)
		return diem(x) > diem(y)
	end)
	-- hai tay cùng làm (gần nhau, cùng chìa ra) -> lấy giữa; không thì tay đang chìa ra
	if #ds >= 2 and math.abs(diem(ds[1]) - diem(ds[2])) < 0.3 and (ds[1] - ds[2]).Magnitude < 2.5 then
		return (ds[1] + ds[2]) / 2
	end
	return ds[1]
end
local TRUNG_VONG_LAU, TRUNG_DAY_LAU = 2.4, 3
local QUA_VAI_B = { quavaicao = true, vaisat = true, vaitren = true, lungrong = true, dayvai = true }
local POV_LAU = 2.4 -- góc nhìn thứ nhất: giây máy tiến từ sau đầu người nghe lại gần
local LAO_LAU = { lao = 0.3, laotrung = 0.3, laothan = 0.38, laotren = 0.3, laocheo = 0.3 } -- giây máy lao của 3 cỡ lao vào
local DON_LAU = 2.4 -- giây máy chạy (khởi động chậm, giữ nửa lưng một nhịp, rồi êm dần lúc tới)
local function laDon(m): boolean
	local a, b = m.a, m.b
	if m.loai ~= "toanthap" or not (a and b and a.model.Parent and b.model.Parent) then
		return false
	end
	local kc = phang(a.root.Position - b.root.Position).Magnitude
	return kc > 1.5 and kc < 24
end
-- CÚ MÁY CHẠY (2026-12-24, user duyệt B1-B9 + D7): giây máy chạy hết cú
--  keora: kéo lùi lộ cảnh · liavut: lia vụt sang người nói · dollyzoom: chóng mặt · thangtren: từ trên cao xoay xuống
--  thanlenmat: lia từ thân lên mặt · caulen: cẩu máy lên cao · camtay: máy cầm tay (rung, không hết)
--  truotngang: trượt ngang · xoayvong: xoay vòng 360° · toanbay: toàn cảnh bay vào (flycam) · zoommat: zoom phản ứng
local CHAY_LAU = { liangang = 2.6, liadoc = 2.6, nghiengdan = 3, keora = 3, liavut = 0.6, dollyzoom = 2.5, thangtren = 3.6, thanlenmat = 2.9, caulen = 3, truotngang = 3,
	xoayvong = 3.6, toanbay = 3, zoommat = 0.5, dayvai = DAY_LAU, trungday = 3, trungvong = 2.4, pov = POV_LAU }
local function smk(x: number): number
	local k = math.clamp(x, 0, 1)
	return k * k * (3 - 2 * k)
end
-- thời gian đã chạy của cảnh: m.nhanh > 1 khi câu thoại ngắn hơn cú máy (máy chạy nhanh hơn cho kịp tới đích, D5).
-- Storyboard (dàn cảnh): cú máy chạy chụp KHUNG CHÍNH = cuối cú máy (D6); xoay vòng / cầm tay chụp lúc đầu
local function troiCua(m): number
	if M.chiDanCanh then
		if m.loai == "xoayvong" or m.loai == "camtay" or TAY_LAU[m.loai] then
			return 0
		end
		if CHAY_LAU[m.loai] or LAO_LAU[m.loai] or laDon(m) then
			return 99
		end
	end
	return (os.clock() - (m.t0 or os.clock())) * (m.nhanh or 1)
end
-- còn bao nhiêu giây (đồng hồ thật) nữa cú máy mới chạy xong (0 = cảnh đứng yên hoặc đã xong)
local function conLaiChay(m): number
	if not m or not m.t0 then
		return 0
	end
	local L = CHAY_LAU[m.loai] or (if laDon(m) then DON_LAU else nil) or (if TAY_LAU[m.loai] then TAY_LAU[m.loai] + 1 else nil)
	if not L then
		return 0
	end
	return math.max(0, L / (m.nhanh or 1) - (os.clock() - m.t0))
end
local function donK(m): number
	return smk(troiCua(m) / DON_LAU)
end

-- dựng khung hình theo loại cảnh; lech = góc xoay thêm (độ), nang = nâng máy (stud)
local function dungGoc(m, lech: number, nang: number): CFrame?
	local loai = m.loai
	local troi = troiCua(m)
	local ben = m.ben or 1
	local quay = ben * math.min(troi, 6) * 2.2 + lech -- máy trôi chậm quanh nhân vật cho cảnh "sống"
	local len = Vector3.new(0, nang, 0)
	if laDon(m) then
		local a, b = m.a, m.b
		local ra, rb = a.root.Position, b.root.Position
		local D = phang(ra - rb).Magnitude
		local d = xoayY(phang(ra - rb).Unit, lech)
		local phai = Vector3.new(-d.Z, 0, d.X) * ben
		local szB = b.model:GetExtentsSize()
		local nuaB = math.clamp(math.max(szB.X, szB.Z) / 2, 1, 4)
		local dat = ra.Y - (a.caoGoc or 3)
		local k = donK(m)
		-- đầu: thấp sau lưng b, dạt ra mép người b (nửa lưng b chiếm một bên khung, vẫn thấy rõ a)
		local dau = rb - d * (2.6 + nuaB * 0.3) + phai * (nuaB + 1.8)
		dau = Vector3.new(dau.X, dat + 1.5, dau.Z)
		-- cuối: thấp trước mặt a, hơi ngước lên mặt (đường máy chạy song song, không chui qua người b)
		local cuoi = ra - d * math.clamp(D * 0.6, 3.5, 6) + phai * (nuaB + 0.8)
		cuoi = Vector3.new(cuoi.X, dat + 2.1, cuoi.Z)
		local nhin = (ra + Vector3.new(0, 0.9, 0)):Lerp(a.head.Position + Vector3.new(0, 0.15, 0), k)
		return CFrame.lookAt(dau:Lerp(cuoi, k) + len, nhin)
	end
	if loai == "toanbay" then
		-- TOÀN CẢNH BAY VÀO (D7, flycam): từ cao và xa lướt xuống, vòng nhẹ, dừng ở khung toàn cảnh thường
		local tam, xa = tamCoMat(m.a)
		local function diemBay(kk: number, th: number): Vector3
			local kc = math.max(18, xa * 1.5) * (2.05 - 1.05 * kk)
			local hg = xoayY(Vector3.new(0.45 * ben, 0, 1).Unit, ben * 25 * (1 - kk) + lech + th)
			return tam + hg * kc + Vector3.new(0, kc * 0.36 + 6 * (1 - kk), 0)
		end
		if m._bayLech == nil then
			-- chọn hướng bay không xuyên cổng / cây / mái: thử 8 hướng, đếm tia bị chắn dọc đường bay
			local bo = {}
			for _, x in C.danhSach do
				table.insert(bo, x.model)
			end
			tiaChe.FilterDescendantsInstances = bo
			local tot, it = 0, math.huge
			for _, th in { 0, 45, -45, 90, -90, 135, -135, 180 } do
				local diem, truoc = math.abs(th) / 400, nil
				for _, kk in { 0, 0.3, 0.6, 0.85, 1 } do
					local p = diemBay(kk, th)
					local dich = tam + Vector3.new(0, 1, 0)
					if chanThat(workspace:Raycast(p, dich - p, tiaChe)) then
						diem += 1
					end
					if truoc and chanThat(workspace:Raycast(truoc, p - truoc, tiaChe)) then
						diem += 2
					end
					truoc = p
				end
				if diem < it then
					it, tot = diem, th
				end
			end
			m._bayLech = tot
		end
		local k = smk(troi / CHAY_LAU.toanbay)
		return CFrame.lookAt(diemBay(k, m._bayLech) + len, tam + Vector3.new(0, 1, 0))
	end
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
	local h = diemDau(a)
	local r = a.root.Position
	local f = huongMat(a)
	-- 2026-12-22: người đang NẰM (ngã, ngất): góc cận tính theo hướng mặt người đứng nên máy dí sát vào mũ/thân.
	-- Luôn quay từ trên chéo xuống, đủ xa thấy cả người và mặt (trừ toàn cảnh / two-shot / qua vai)
	if a.trangThai == "nam" and not HAI_NGUOI[loai] and loai ~= "quavai" and loai ~= "nhom3" and not QUA_VAI_B[loai] then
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
	elseif loai == "cando" or loai == "candothap" then
		-- cận đồ vật: máy ở phía bên kia đồ vật so với chủ nhân, nhìn về phía chủ nhân
		local v = m.vat
		if not v or not v.Parent then
			return nil
		end
		local c, R = hopVat(v)
		if not c then
			return nil
		end
		local ra = phang(c - r)
		ra = if ra.Magnitude > 0.5 then ra.Unit else f
		if loai == "cando" then
			local pos = c + xoayY(ra, ben * 10) * math.max(2, R * 2.8) + Vector3.new(0, R * 0.6, 0) + len
			return CFrame.lookAt(pos, c + Vector3.new(0, R * 0.1, 0))
		end
		-- bản thấp: đồ vật ở góc dưới, thấy rõ mặt chủ nhân đứng sau
		local pos = c + xoayY(ra, ben * 12) * math.max(2.8, R * 4.3) + Vector3.new(0, R * 0.3, 0) + len
		return CFrame.lookAt(pos, c:Lerp(h, 0.33))
	elseif loai == "dacta" then
		local s = math.clamp(a.head.Size.Y / 1.2, 0.7, 3)
		return CFrame.lookAt(h + xoayY(f, ben * 8 + quay) * (2.2 * s) + Vector3.new(0, 0.12 * s, 0) + len, h + Vector3.new(0, 0.12 * s, 0))
	elseif loai == "satdat" or loai == "satdatrong" or loai == "phanung" or loai == "quavat" then
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		if loai == "satdat" then
			-- sát đất ngước: máy cách 6 stud, cao 0,6 stud trên đất, thấy rõ mặt
			local pos = phang(r) + xoayY(f, ben * 22 + quay) * (6 * sc) + Vector3.new(0, dat + 0.6 * sc, 0) + len
			return CFrame.lookAt(pos, h + Vector3.new(0, 0.1 * sc, 0))
		elseif loai == "satdatrong" then
			local pos = phang(r) + xoayY(f, ben * 25 + quay) * (3.6 * sc) + Vector3.new(0, dat + 0.4 * sc, 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, dat + 4.9 * sc, r.Z))
		elseif loai == "phanung" then
			local pos = phang(r) + xoayY(f, ben * 22 + quay) * (4.6 * sc) + Vector3.new(0, dat + 3.6 * sc, 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, dat + 4.2 * sc, r.Z))
		end
		-- qua vật tiền cảnh: chọn 1 lần cho cả cảnh (khỏi giật), không có vật thì quay thấp như trang 3D
		if m.vatTruoc == nil then
			m.vatTruoc = timVatTruoc(a, f, sc) or false
		end
		local v = m.vatTruoc
		if v and v.Parent then
			local c, R = hopVat(v)
			if c then
				local ra = phang(c - r)
				ra = if ra.Magnitude > 0.5 then ra.Unit else f
				local ngang = Vector3.new(-ra.Z, 0, ra.X) * ben
				local y = math.clamp(c.Y + (v :: BasePart).Size.Y * 0.5 - 0.3, dat + 0.8, dat + 3 * sc)
				local pos = Vector3.new(c.X, y, c.Z) + ra * (R + 2) + ngang * (R * 0.8) + len
				return CFrame.lookAt(pos, h + Vector3.new(0, -0.6 * sc, 0))
			end
		end
		local pos = phang(r) + xoayY(f, ben * 20 + quay) * (7.5 * sc) + Vector3.new(0, r.Y - 1.2 * sc, 0) + len
		return CFrame.lookAt(pos, h + Vector3.new(0, -0.6 * sc, 0))
	elseif CAN_RONG[loai] then
		local P = CAN_RONG[loai]
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		local pos = phang(r) + xoayY(f, ben * 20 + quay) * (4.6 * sc) + Vector3.new(0, dat + P[1] * sc, 0) + len
		local cf = CFrame.lookAt(pos, Vector3.new(r.X, dat + P[2] * sc, r.Z))
		if P[3] ~= 0 then
			cf *= CFrame.Angles(0, 0, math.rad(ben * P[3]))
		end
		return cf
	elseif TAY_LAU[loai] then
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		if troi >= TAY_LAU[loai] then
			-- đã thấy tay: CẮT sang trung cảnh ngang ngực (như trung34) để người xem theo dõi cả hành động
			local pos = phang(r) + xoayY(f, ben * 40 + quay) * (7 * sc) + Vector3.new(0, dat + 3.8 * sc, 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, dat + 3.9 * sc, r.Z))
		end
		local H = banTay(a)
		if loai == "cantay" then
			-- tay đang cầm đồ (trứng, vương miện...): lùi máy theo cỡ đồ vật để đồ không che kín khung
			local kcTay = 2.6 * sc
			local vc = C.doCam and C.doCam(a)
			if vc and vc:IsA("BasePart") then
				kcTay = math.max(kcTay, vc.Size.Magnitude * 1.6 + 1.2 * sc)
			elseif vc and vc:IsA("Model") then
				kcTay = math.max(kcTay, vc:GetExtentsSize().Magnitude * 1.6 + 1.2 * sc)
			end
			local pos = H + xoayY(f, ben * 18 + lech) * kcTay + Vector3.new(0, 1.1 * sc, 0) + len
			return CFrame.lookAt(pos, H + Vector3.new(0, -0.1 * sc, 0))
		end
		local pos = h + f * (a.head.Size.Z * 0.5 + 0.5) + Vector3.new(0, 0.4 * sc, 0)
		local dich = H + f * (0.3 * sc) + Vector3.new(0, -0.2 * sc, 0)
		-- D11: vành mũ / tóc / phụ kiện của chính nhân vật lọt trước ống kính -> hạ máy xuống dưới vành, nhích ra trước
		local pk = {}
		for _, x in a.model:GetChildren() do
			if x:IsA("Accessory") then
				table.insert(pk, x)
			end
		end
		if #pk > 0 then
			local tia = RaycastParams.new()
			tia.FilterType = Enum.RaycastFilterType.Include
			tia.FilterDescendantsInstances = pk
			local ol = OverlapParams.new()
			ol.FilterType = Enum.RaycastFilterType.Include
			ol.FilterDescendantsInstances = pk
			for _ = 1, 8 do
				local huong = (dich - pos).Unit
				local che = workspace:Raycast(pos, huong * 1.6 * sc, tia) ~= nil or #workspace:GetPartBoundsInRadius(pos, 0.45 * sc, ol) > 0
				if not che then
					break
				end
				pos += Vector3.new(0, -0.25 * sc, 0) + f * (0.18 * sc)
			end
		end
		return CFrame.lookAt(pos, dich)
	elseif loai == "trung34" or loai == "trungnghieng" or loai == "trungvong" or loai == "trungday" then
		-- trung cảnh mới: khung từ đầu gối tới hết mũ, máy ngang ngực
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		local goc, kc, cao, nhin = ben * 40 + quay, 7, 3.8, 3.9
		if loai == "trungnghieng" then
			goc, cao = ben * 35 + quay, 3.6
		elseif loai == "trungvong" then
			-- trôi vòng: lượn 70° quanh nhân vật trong 2,4 giây, khởi động và dừng êm
			local k = math.clamp(troi / TRUNG_VONG_LAU, 0, 1)
			k = k * k * (3 - 2 * k)
			goc = ben * (-20 + 70 * k) + lech
		elseif loai == "trungday" then
			-- đẩy chậm: từ toàn thân trượt vào khung từ gối lên trong 3 giây
			local k = math.clamp(troi / TRUNG_DAY_LAU, 0, 1)
			k = k * k * (3 - 2 * k)
			goc, kc, cao, nhin = ben * 55 + lech, 10.5 - 4 * k, 3.6, 3.4 + 0.5 * k
		end
		local pos = phang(r) + xoayY(f, goc) * (kc * sc) + Vector3.new(0, dat + cao * sc, 0) + len
		local cf = CFrame.lookAt(pos, Vector3.new(r.X, dat + nhin * sc, r.Z))
		if loai == "trungnghieng" then
			cf *= CFrame.Angles(0, 0, math.rad(ben * 12))
		end
		return cf
	elseif loai == "nhom3" then
		-- nhóm 3 người: máy đứng ngoài nhóm, chếch 75° so với hướng mặt người chính, đủ xa thấy cả nhóm
		local tam, xa = tamCoMat(a)
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		local pos = phang(tam) + xoayY(f, ben * 75 + quay) * math.max(9 * sc, xa * 2.1) + Vector3.new(0, dat + 4.2 * sc, 0) + len
		return CFrame.lookAt(pos, Vector3.new(tam.X, dat + 3.2 * sc, tam.Z))
	elseif loai == "trungdoi" then
		-- hai người đối mặt, trung cảnh: máy vuông góc đường nối hai người, gần hơn "doi", thấy cả hai từ gối lên
		local b = m.b
		if not b or not b.model.Parent then
			return nil
		end
		local bh = b.head.Position
		local d = phang(bh - h)
		if d.Magnitude < 0.5 then
			return nil
		end
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		local giua = (h + bh) / 2
		local vuong = xoayY(Vector3.new(-d.Z, 0, d.X).Unit * ben, quay * 0.6)
		local pos = phang(giua) + vuong * math.max(6 * sc, d.Magnitude * 0.95) + Vector3.new(0, dat + 3.6 * sc, 0) + len
		return CFrame.lookAt(pos, Vector3.new(giua.X, dat + 3.5 * sc, giua.Z))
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
		-- máy lùi ra và dạt hẳn sang bên: vai người trước máy chỉ còn một mép nhỏ ở rìa khung,
		-- người được quay đứng rõ, to (ống kính hẹp FOV 38)
		local pos = bh - d * (2.9 + nuaB * 0.5) + phai * benVai * (nuaB + 3.2) + Vector3.new(0, -0.35, 0) + len
		-- ngắm lệch ra xa người trước máy -> vai họ bị đẩy ra rìa khung (~1/5), người được quay gần giữa
		return CFrame.lookAt(pos, h + phai * benVai * 0.8 + Vector3.new(0, nhinLen * 0.5, 0))
	elseif loai == "quavaicao" then
		-- QUA VAI NHÌN XUỐNG (2026-12-24, ảnh mẫu của user): người đứng áp đảo (b) ở tiền cảnh, lưng + đầu chiếm
		-- gần nửa khung một bên; máy cao hơn đầu b nhìn chếch xuống người bị nhìn (a: quỳ, ngồi, khóc) ở 1/3 bên kia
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
		local phai = Vector3.new(-d.Z, 0, d.X) * (if lech < 0 then -ben else ben)
		local s = math.clamp(b.head.Size.Y / 1.2, 0.7, 3)
		local pos = bh - d * (3.4 * s) + phai * (4.2 * s) + Vector3.new(0, 1 * s, 0) + len
		-- ngắm thẳng a rồi XOAY NGANG máy 22° về phía b -> a sang 1/3 bên kia, tách hẳn khỏi lưng b
		local cf = CFrame.lookAt(pos, r + Vector3.new(0, 0.6, 0))
		local bTrai = cf.RightVector:Dot(bh - pos) < 0
		return CFrame.new(pos) * CFrame.Angles(0, math.rad(if bTrai then 22 else -22), 0) * cf.Rotation
	elseif SAU_LUNG[loai] then
		local P = SAU_LUNG[loai]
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
		local phai = Vector3.new(-d.Z, 0, d.X) * (if lech < 0 then -ben else ben)
		local s = math.clamp(b.head.Size.Y / 1.2, 0.7, 3)
		local k = 1
		if P[6] then
			k = math.clamp(troi / DAY_LAU, 0, 1)
			k = k * k * (3 - 2 * k)
		end
		local lui = P[1] - (P[6] or 0) * k
		local ngang = P[2] + (P[7] or 0) * (1 - k)
		local pos = bh - d * (lui * s) + phai * (ngang * s) + Vector3.new(0, P[3] * s, 0) + len
		-- ngắm thẳng a rồi xoay ngang về phía b -> a sang 1/3 bên kia, gáy/vai b chiếm phía còn lại
		local cf = CFrame.lookAt(pos, (h + r) / 2 + Vector3.new(0, P[4], 0))
		local bTrai = cf.RightVector:Dot(bh - pos) < 0
		return CFrame.new(pos) * CFrame.Angles(0, math.rad(if bTrai then P[5] else -P[5]), 0) * cf.Rotation
	elseif loai == "pov" then
		-- GÓC NHÌN THỨ NHẤT (2026-12-24 theo ý user): người đang nói (a) LUÔN Ở GIỮA màn hình.
		-- Máy bắt đầu sau đầu người nghe (b) rồi TIẾN LẠI GẦN: phần đầu/tóc b to dần ở mép dưới một bên,
		-- máy cao hơn đầu b theo tỉ lệ nên vai/tay b không lọt vào khung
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
		local phai = Vector3.new(-d.Z, 0, d.X) * (if lech < 0 then -ben else ben)
		local s = math.clamp(b.head.Size.Y / 1.2, 0.7, 3) -- đầu to (mô hình lớn) thì máy lùi theo tỉ lệ
		local k = math.clamp(troi / POV_LAU, 0, 1)
		k = k * k * (3 - 2 * k)
		local lui = (3.6 - 1.6 * k) * s
		local pos = bh - d * lui + phai * (lui * 1.15) + Vector3.new(0, lui * 0.45, 0) + len
		return CFrame.lookAt(pos, h + Vector3.new(0, -0.4, 0))
	elseif loai == "lung" then
		-- NHÌN THEO (2026-12-24 theo ý user): TRỌNG TÂM LÀ NGƯỜI ĐANG BỊ NHÌN (b), đứng GIỮA khung, to, rõ nét.
		-- Máy thấp ngang hông sau lưng người đang nhìn (a), dạt sang bên: lưng/vai a chỉ còn một mép mờ ở góc khung,
		-- người xem "nhìn theo" a về phía b. Ống hẹp (FOV 32) để b to dù đứng xa.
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
		local pos = phang(r) - d * (3.6 + nua * 0.4) + phai * ben * (nua + 3.4)
		pos = Vector3.new(pos.X, r.Y - a.caoGoc + 2 + nua * 0.2, pos.Z) + len
		-- ngắm ngực người bị nhìn -> họ nằm giữa khung (đầu ở 1/3 trên)
		return CFrame.lookAt(pos, dich + Vector3.new(0, -1.1, 0))
	elseif LAO_LAU[loai] then
		-- LAO VÀO (2026-12-24, 3 cỡ như kênh gốc): máy lao vụt rồi dừng gắt, ống kính thu theo (M.fov)
		--  lao      : cận mặt người đang nói (đầu + vai)
		--  laotrung : trung cảnh, từ gối trở lên
		--  laothan  : cả người đang hành động (đánh, ngã, chạy), chừa khoảng trước mặt
		local k = math.clamp(troi / LAO_LAU[loai], 0, 1)
		k = 1 - (1 - k) ^ 3
		if loai == "lao" then
			local kc = 12 - (12 - (if m.noi then 3.4 else 3.0)) * k
			local hg = xoayY(f, ben * 14 + lech)
			return CFrame.lookAt(h + hg * kc + Vector3.new(0, -0.3, 0) + len, h + Vector3.new(0, nhinLen * 0.5, 0))
		elseif loai == "laotren" then
			-- lao vào từ trên (2026-12-24 theo ý user): máy lao NGANG ở tầm cổ, hơi nhìn xuống,
			-- dừng ở khung CẢ NGƯỜI (đủ đầu, mũ tới chân), ưu tiên phần trên một chút
			local cao = math.max(a.model:GetExtentsSize().Y, 4)
			local dat = r.Y - (a.caoGoc or 3)
			local kc = (3 - 1.55 * k) * cao
			local hg = xoayY(f, ben * 18 + lech)
			local pos = r + hg * kc
			return CFrame.lookAt(Vector3.new(pos.X, dat + cao * 0.88, pos.Z) + len, Vector3.new(r.X, dat + cao * 0.6, r.Z))
		elseif loai == "laocheo" then
			-- lao vào chếch trên (2026-12-24, ảnh mẫu user): máy ở cao hơn đầu, nhìn xuống ~28°,
			-- lao tới rồi dừng ở khung cả người đứng giữa (đủ tay giơ lên), thấy nền đất bên dưới
			local cao = math.max(a.model:GetExtentsSize().Y, 4)
			local dat = r.Y - (a.caoGoc or 3)
			local T = Vector3.new(r.X, dat + cao * 0.65, r.Z)
			local el = math.rad(28)
			local hg = xoayY(f, ben * 15 + lech) * math.cos(el) + Vector3.new(0, math.sin(el), 0)
			local kc = (3 - (3 - 1.9) * k) * cao
			return CFrame.lookAt(T + hg * kc + len, T)
		elseif loai == "laotrung" then
			local kc = 15 - (15 - 4.8) * k
			local hg = xoayY(f, ben * 20 + lech)
			return CFrame.lookAt(r + hg * kc + Vector3.new(0, 1.15, 0) + len, r + Vector3.new(0, 0.95, 0))
		end
		local cao = math.max(a.model:GetExtentsSize().Y, 4)
		local dat = r.Y - (a.caoGoc or 3)
		local kc = (2.6 - 1.15 * k) * cao
		local hg = xoayY(f, ben * 28 + lech)
		local tam = Vector3.new(r.X, dat + cao * 0.5, r.Z)
		local pos = r + hg * kc
		return CFrame.lookAt(Vector3.new(pos.X, dat + cao * 0.4, pos.Z) + len, tam)
	elseif CHAY_LAU[loai] or loai == "camtay" then
		-- CÚ MÁY CHẠY B1-B9 (đơn vị theo người cao thường: đất 0, hông 3, giữa đầu 4,6 — nhân sc)
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		local function cao(y: number): number
			return dat + y * sc
		end
		if loai == "keora" then
			-- kéo lùi lộ cảnh: từ cận mặt lùi xa + lên cao, điểm nhìn trôi từ mặt về giữa nhóm
			local k = smk(troi / CHAY_LAU.keora)
			local tam = tamCoMat(a)
			local pos = h + xoayY(f, ben * (15 + 25 * k) + lech) * ((3.5 + 18.5 * k) * sc) + Vector3.new(0, (-0.3 + 8 * k) * sc, 0) + len
			return CFrame.lookAt(pos, h:Lerp(tam, k) + Vector3.new(0, 0.2 * sc, 0))
		elseif loai == "liavut" then
			-- lia vụt: máy đứng yên giữa hai người, giữ ở người vừa nói 0,12 giây rồi vụt 0,22 giây sang người nói mới
			local b = m.b
			local bh = if b and b.model.Parent then b.head.Position else h + xoayY(f, 60) * 6
			local d = phang(bh - h)
			if d.Magnitude < 0.5 then
				d = xoayY(f, 90)
			end
			local giua = (h + bh) / 2
			local vuong = xoayY(Vector3.new(-d.Z, 0, d.X).Unit * ben, lech) -- lech: né người / vật chắn
			local pos = phang(giua) + vuong * math.max(7 * sc, d.Magnitude * 0.9) + Vector3.new(0, cao(3.7), 0) + len
			local k = smk((troi - 0.12) / 0.22)
			local nhin = bh:Lerp(h, k) + Vector3.new(0, -0.5 * sc, 0)
			-- ống kính: người cũ và người mới đều vừa khung cận (đầu + vai) theo khoảng cách
			local function fv(q: Vector3): number
				return 2 * math.deg(math.atan(1.9 * sc / math.max((q - pos).Magnitude, 1)))
			end
			m._fov = fv(bh) + (fv(h) - fv(bh)) * k
			return CFrame.lookAt(pos, nhin)
		elseif loai == "dollyzoom" then
			-- chóng mặt (Hitchcock): máy lùi ra, ống kính thu vào bù lại -> mặt giữ cỡ, hậu cảnh phóng to
			local k = smk(troi / CHAY_LAU.dollyzoom)
			local d = 5 + 9 * k
			m._fov = 2 * math.deg(math.atan(math.tan(math.rad(30)) * 5 / d))
			return CFrame.lookAt(h + xoayY(f, ben * 55 + lech) * (d * sc) + Vector3.new(0, -0.3 * sc, 0) + len, h)
		elseif loai == "thangtren" then
			-- từ trên cao gần thẳng xuống, vừa xoay vòng quanh nhóm vừa hạ dần -> lần lượt thấy mặt từng người
			local x = math.clamp(troi / CHAY_LAU.thangtren, 0, 1)
			local k = smk(x)
			local tam = tamCoMat(a)
			local goc = 200 + (65 - 200) * x
			local pos = phang(tam) + xoayY(f, ben * goc + lech) * ((3 + 10 * k) * sc) + Vector3.new(0, cao(17 - 8.5 * k), 0) + len
			return CFrame.lookAt(pos, Vector3.new(tam.X, cao(4.2), tam.Z))
		elseif loai == "thanlenmat" then
			-- lia từ thân lên mặt: máy thấp ngang hông, ngước dần từ thân lên tới mặt
			local k = smk((troi - 0.3) / 2.6)
			local pos = phang(r) + xoayY(f, ben * 18 + lech) * ((3.4 + 0.3 * k) * sc) + Vector3.new(0, cao(2.4 + 2.3 * k), 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, cao(2.5 + 2.15 * k), r.Z))
		elseif loai == "caulen" then
			-- cẩu máy lên cao: từ thấp ngang gối bay lên cao nhìn xuống nhân vật
			local k = smk(troi / CHAY_LAU.caulen)
			local pos = r + xoayY(f, ben * 30 + lech) * ((6 + 4 * k) * sc) + Vector3.new(0, (-1.5 + 13.5 * k) * sc, 0) + len
			return CFrame.lookAt(pos, h + Vector3.new(0, -1.5 * k * sc, 0))
		elseif loai == "truotngang" then
			-- trượt ngang: máy chạy song song bên cạnh nhân vật, nhìn vuông góc -> cảnh vật trượt qua (người chạy thì máy đi theo)
			local k = smk(troi / CHAY_LAU.truotngang)
			local ben90 = xoayY(f, 90 * ben + lech)
			local doc = (-3 + 13 * k) * sc
			local pos = phang(r) + ben90 * (13 * sc) + f * doc + Vector3.new(0, cao(3), 0) + len
			return CFrame.lookAt(pos, phang(r) + f * (doc + 0.5 * sc) + Vector3.new(0, cao(3.2), 0))
		elseif loai == "xoayvong" then
			-- xoay vòng quanh 360° mỗi 3,6 giây, máy ngang ngực
			local goc = (troi % 3.6) / 3.6 * 360
			return CFrame.lookAt(r + xoayY(f, ben * goc + lech) * (8 * sc) + Vector3.new(0, 0.6 * sc, 0) + len, h + Vector3.new(0, -0.6 * sc, 0))
		elseif loai == "zoommat" then
			-- zoom phản ứng: máy trước mặt, ống kính phóng vụt vào mặt trong 0,15 giây (M.fov) + rung
			return CFrame.lookAt(h + xoayY(f, ben * 12 + lech) * (5 * sc) + Vector3.new(0, -0.2 * sc, 0) + len, h + Vector3.new(0, 0.1 * sc, 0))
		elseif loai == "liangang" then
			-- lia ngang: máy đứng yên một chỗ, giữ người cũ 0,5 giây rồi xoay đầu từ từ sang người được gọi tên
			local b = m.b
			local bh = if b and b.model.Parent then b.head.Position else h + xoayY(f, 70) * 7
			local d = phang(bh - h)
			if d.Magnitude < 0.5 then
				d = xoayY(f, 90)
			end
			local giua = (h + bh) / 2
			local vuong = xoayY(Vector3.new(-d.Z, 0, d.X).Unit * ben, lech) -- lech: né người / vật chắn
			local pos = phang(giua) + vuong * math.max(10 * sc, d.Magnitude * 1.1) + Vector3.new(0, cao(3.6), 0) + len
			local k = smk((troi - 0.5) / 2.1)
			return CFrame.lookAt(pos, bh:Lerp(h, k) + Vector3.new(0, -0.6 * sc, 0))
		elseif loai == "liadoc" then
			-- lia dọc từ chân lên: máy thấp sát đất trước mặt, đứng yên, ngước dần từ giày lên tới mặt
			local k = smk((troi - 0.3) / 2.3)
			local pos = phang(r) + xoayY(f, ben * 12 + lech) * (6 * sc) + Vector3.new(0, cao(0.7), 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, cao(0.35 + 4.3 * k), r.Z))
		elseif loai == "nghiengdan" then
			-- nghiêng dần: khung đang thẳng thì từ từ nghiêng 20 độ trong lúc máy tiến vào (mọi thứ bắt đầu sai)
			local k = smk(troi / CHAY_LAU.nghiengdan)
			local pos = h + xoayY(f, ben * 20 + lech) * ((8 - 2 * k) * sc) + Vector3.new(0, -0.5 * sc, 0) + len
			return CFrame.lookAt(pos, h + Vector3.new(0, -0.3 * sc, 0)) * CFrame.Angles(0, 0, math.rad(20 * ben * k))
		elseif loai == "camtay" then
			-- máy cầm tay: khung cận vừa, rung lắc tự nhiên như người cầm máy chạy theo
			local t = os.clock()
			local x = math.sin(t * 1.7) * 0.12 + math.sin(t * 3.1) * 0.05
			local y = math.sin(t * 2.3) * 0.1
			local pos = h + xoayY(f, ben * 26 + quay) * (6 * sc) + Vector3.new(x * sc, (-1 + y) * sc, x * 0.5 * sc) + len
			return CFrame.lookAt(pos, h + Vector3.new(0, 0.2 * sc, 0)) * CFrame.Angles(0, 0, math.rad(math.sin(t * 1.3) * 2))
		end
		-- các cú cũ có trong CHAY_LAU (dayvai, trungday, trungvong, pov, toanbay) đã dựng ở nhánh riêng
		return nil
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

-- ẨN VẬT CHE MÁY (2026-12-24): cây, cột, biển, tường, mái... nằm giữa ống kính và nhân vật -> ẩn tạm trên hình
-- (LocalTransparencyModifier, chỉ máy quay thấy; map KHÔNG bị xóa), hết che 0,5 giây thì hiện lại.
-- Không ẩn: nhân vật, đồ vật cầm được (DoVat), vật tiền cảnh cố ý (qua vật / cận vật), sàn đất rộng dưới chân.
local anVat: { [Instance]: { cu: number, het: number, gui: boolean? } } = {}
local coAn: { [Instance]: number } = {}
local tiaAn = RaycastParams.new()
tiaAn.FilterType = Enum.RaycastFilterType.Exclude
local vungAn = OverlapParams.new()
vungAn.FilterType = Enum.RaycastFilterType.Exclude
local function nhomAn(p: Instance): Instance
	-- gom cả cây / biển / cột nhỏ (Model dưới 30 stud) để ẩn trọn, không còn lá lơ lửng
	local g = p
	while g.Parent and g.Parent ~= workspace and g.Parent:IsA("Model") do
		local md = g.Parent :: Model
		local co = coAn[md]
		if not co then
			local ok, ex = pcall(function()
				return md:GetExtentsSize().Magnitude
			end)
			co = if ok then ex else 999
			coAn[md] = co
		end
		if co > 30 then
			break
		end
		g = md
	end
	return g
end
local function anDuoc(p: Instance, thapNhat: number, giu: Instance?): boolean
	if not p:IsA("BasePart") or p:IsA("Terrain") then
		return false
	end
	if p.Transparency >= 0.85 then
		return false
	end
	if giu and (p == giu or p:IsDescendantOf(giu) or giu:IsDescendantOf(p)) then
		return false
	end
	if p:FindFirstAncestor("DoVat") then
		return false
	end
	local md = p:FindFirstAncestorWhichIsA("Model")
	while md do
		if md:FindFirstChildOfClass("Humanoid") then
			return false
		end
		md = md:FindFirstAncestorWhichIsA("Model")
	end
	-- sàn / nền rộng dưới chân nhân vật: giữ nguyên
	local sz = p.Size
	if math.min(sz.X, sz.Z) > 10 and sz.Y < 6 and p.Position.Y + sz.Y / 2 < thapNhat then
		return false
	end
	-- bục / bậc / xe mà nhân vật đang đứng trên: ẩn đi thì người lơ lửng -> giữ
	local bp = p :: BasePart
	for _, x in C.danhSach do
		if x.root and x.root.Parent then
			local o = bp.CFrame:PointToObjectSpace(x.root.Position)
			if math.abs(o.X) < sz.X / 2 + 0.6 and math.abs(o.Z) < sz.Z / 2 + 0.6 and o.Y > 0 and o.Y < sz.Y / 2 + 6 then
				return false
			end
		end
	end
	return true
end
local function anMot(x: Instance, het: number)
	local function an1(q: Instance)
		local cu = anVat[q]
		if cu then
			cu.het = het
			return
		end
		if q:IsA("BasePart") then
			anVat[q] = { cu = q.LocalTransparencyModifier, het = het }
			q.LocalTransparencyModifier = 1
		elseif q:IsA("Decal") or q:IsA("Texture") then
			anVat[q] = { cu = q.LocalTransparencyModifier, het = het }
			q.LocalTransparencyModifier = 1
		elseif q:IsA("SurfaceGui") or q:IsA("BillboardGui") then
			anVat[q] = { cu = 0, het = het, gui = q.Enabled }
			q.Enabled = false
		end
	end
	an1(x)
	for _, q in x:GetDescendants() do
		an1(q)
	end
end
local function traAn(q: Instance, v)
	pcall(function()
		if v.gui ~= nil then
			(q :: any).Enabled = v.gui
		else
			(q :: any).LocalTransparencyModifier = v.cu
		end
	end)
end
function M.hienLaiHet()
	for q, v in anVat do
		traAn(q, v)
	end
	anVat = {}
end
local function anCheMay(cf: CFrame, diem: { Vector3 }, bo: { Instance }, giu: Instance?)
	local now = os.clock()
	local het = now + 0.5
	local thapNhat = math.huge
	for _, d in diem do
		thapNhat = math.min(thapNhat, d.Y - 1.5)
	end
	local loai = table.clone(bo)
	for _, x in C.danhSach do
		table.insert(loai, x.model)
	end
	local cam = cf.Position
	for _, d in diem do
		for _ = 1, 5 do
			tiaAn.FilterDescendantsInstances = loai
			local kq = workspace:Raycast(cam, d - cam, tiaAn)
			if not kq then
				break
			end
			local p = kq.Instance
			if not anDuoc(p, thapNhat, giu) then
				break
			end
			local g = nhomAn(p)
			if not anVat[g] then
				print("[AN VAT] " .. g:GetFullName())
			end
			anMot(g, het)
			table.insert(loai, g)
		end
	end
	-- máy lọt trong bụi cây / sát cột: ẩn luôn vật đang ôm lấy ống kính
	vungAn.FilterDescendantsInstances = loai
	for _, p in workspace:GetPartBoundsInRadius(cam, 1.3, vungAn) do
		if anDuoc(p, thapNhat, giu) then
			anMot(nhomAn(p), het)
		end
	end
	for q, v in anVat do
		if v.het < now then
			traAn(q, v)
			anVat[q] = nil
		end
	end
end

-- các cách né khi bị che: xoay quanh nhân vật, rồi nâng máy lên
local THU_NE = { { 0, 0 }, { 30, 0 }, { -30, 0 }, { 60, 0 }, { -60, 0 }, { 0, 2.2 }, { 30, 2.2 }, { -30, 2.2 },
	{ 95, 0 }, { -95, 0 }, { 0, 4.5 }, { 60, 4.5 }, { -60, 4.5 }, { 130, 1.5 }, { -130, 1.5 } }

-- chừa khoảng trống phía trước mặt (look room / bố cục 1/3): ngắm lệch về hướng nhân vật nhìn
local KHOANG_TRUOC = { sat = 0.55, can2 = 0.85, lao = 0.5, laotrung = 0.9, laothan = 1.4, laotren = 0.7, laocheo = 0.5, thap = 0.8, trung = 1.3 }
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
	if laDon(m) then
		-- dồn máy: phải thấy rõ nhân vật chính; lưng người kia ở tiền cảnh là cố ý
		boQua(bo, m.a)
		boQua(bo, m.b)
		for _, p in diemNguoi(m.a, cam) do
			table.insert(diem, p)
		end
		return diem, bo
	end
	if m.loai == "toan" or m.loai == "toanthap" or m.loai == "toanbay" then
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
		-- người bị nhìn là trọng tâm: phải thấy rõ họ; lưng người đang nhìn đứng trước máy là cố ý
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
	if (m.loai == "quavai" or m.loai == "pov" or QUA_VAI_B[m.loai]) and m.b then
		boQua(bo, m.b) -- vai / đầu người đứng trước máy là cố ý
	elseif HAI_NGUOI[m.loai] and m.b then
		boQua(bo, m.b)
		for _, p in diemNguoi(m.b, cam) do
			table.insert(diem, p)
		end
	end
	return diem, bo
end

function M.tinhCam(m): CFrame?
	local a = m.a
	if (GOC_THANG[m.loai] or (TAY_LAU[m.loai] and troiCua(m) < TAY_LAU[m.loai])) and a and a.model.Parent then
		local cf = dungGoc(m, 0, 0)
		if cf then
			return cf
		end
	end
	local toan = (m.loai == "toan" or m.loai == "toanthap" or m.loai == "toanbay" or m.loai == "nhom3") and not laDon(m)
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
			if (m.loai == "quavai" or m.loai == "pov" or QUA_VAI_B[m.loai]) and nguoiCheMat(cf.Position, m.b, a) then
				p += 100
			elseif m.loai == "lung" and nguoiCheMat(cf.Position, a, m.b) then
				p += 100
			elseif laDon(m) and nguoiCheMat(cf.Position, m.b, a) then
				p += 100
			end
			return p
		end
		local goc = dungGoc(m, 0, 0)
		if goc then
			local dg, bg = canThay(m, goc.Position)
			pcall(anCheMay, goc, dg, bg, if m.vatTruoc then m.vatTruoc else m.vat)
		end
		local dangDung = m.ne or THU_NE[1]
		if dangDung ~= THU_NE[1] and cham(THU_NE[1]) < 75 then
			-- vật che đã ẩn: về lại đúng góc kịch bản
			dangDung = THU_NE[1]
			m.neLuot = nil
		end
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
	if (m.loai == "liavut" or m.loai == "dollyzoom") and m._fov then
		f = m._fov -- tính cùng lúc dựng khung (dungGoc)
	elseif m.loai == "zoommat" then
		f = 62 - 38 * (1 - (1 - math.clamp(troiCua(m) / 0.15, 0, 1)) ^ 2) -- phóng vụt 62 -> 24 trong 0,15 giây
	elseif TAY_LAU[m.loai] and troiCua(m) >= TAY_LAU[m.loai] then
		f = 50 -- đã cắt sang trung cảnh
	elseif LAO_LAU[m.loai] then
		local k = math.clamp(troiCua(m) / LAO_LAU[m.loai], 0, 1)
		f = 78 - (78 - f) * k
	elseif laDon(m) then
		f = 66 - 16 * donK(m) -- ống kính thu dần khi dồn tới mặt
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
-- LÀM MỜ HẬU CẢNH như video kênh lớn: máy cận thì nền nhòe, nhân vật nổi bật; toàn cảnh thì nét hết
local CAN = { sat = true, lao = true, laotrung = true, laotren = true, laocheo = true, can2 = true, quavai = true, quavaicao = true, vaisat = true, vaitren = true, dayvai = true, trung34 = true, trungnghieng = true, trungvong = true, trungday = true, cannghieng = true, cannghiengthap = true, canngucrong = true, dacta = true, satdat = true, satdatrong = true, quavat = true, phanung = true, pov = true, thap = true, nghieng = true, tren = true, trung = true, doi = true }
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
		a = m.b -- nhìn theo: lấy nét người bị nhìn (trọng tâm)
	end
	local kc = (camera.CFrame.Position - a.head.Position).Magnitude
	d.FocusDistance = kc
	d.InFocusRadius = math.clamp(kc * 0.25, 2, 10)
	local muc = if m.loai == "lung" then 0.3 elseif laDon(m) then 0.45 elseif CAN[m.loai] then (if kc < 9 then 0.75 elseif kc < 16 then 0.5 else 0.2) else 0.06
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
local KHONG_TRUC = { liangang = true, liadoc = true, toan = true, toanthap = true, toanbay = true, thangtren = true, sau = true, truoc = true, tren = true, ben = true }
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
	if LAO_LAU[m.loai] and not M.chiDanCanh then
		M.tocDo(0.45) -- vệt tốc độ lúc máy lao vào (như kênh gốc)
	end
	-- máy vừa vụt ở cảnh trước (C4): cảnh này quét vào từ phía kia
	if hieu.vutCho then
		hieu.vutCho = false
		if os.clock() - hieu.vutRa < 1.5 then
			hieu.vutVao = os.clock()
		end
	end
	if not M.chiDanCanh then
		local sfx = C.sfx or function() end
		if m.loai == "liavut" then
			task.delay(0.12, function()
				M.tocDo(0.3)
				sfx("vu")
			end)
		elseif m.loai == "zoommat" then
			sfx("dundun")
			task.delay(0.12, function()
				if C.rung then
					pcall(C.rung, 0.35, 1)
				end
			end)
		elseif m.loai == "dollyzoom" then
			sfx("dundun")
		elseif m.loai == "toanbay" or m.loai == "keora" or m.loai == "caulen" then
			sfx("vu")
		end
	end
	print(string.format("[GOC] %s | %s | %s", tostring(m.loai), if m.a then tostring(m.a.ten or m.a.model.Name) else "-",
		if m.b then tostring(m.b.ten or m.b.model.Name) else "-"))
	truoc = hienTai
	hienTai = m
	lanCat = os.clock()
	if m.loai == "toan" or m.loai == "toanthap" or m.loai == "toanbay" then
		soCanCanh = 0
	else
		soCanCanh += 1
	end
	C.datCamTam(m)
end

-- CÂN BẰNG KHO GÓC (D12, 2026-12-24): góc cơ bản ~60%; góc đặc biệt (nghiêng, lao, đặc tả, cú máy chạy...)
-- không lặp lại trong 6 cảnh liền nhau -> phim không đổi kiểu liên tục, không lạm dụng
local CO_BAN = { sat = true, can2 = true, thap = true, trung = true, trung34 = true, quavai = true, doi = true, trungdoi = true,
	lung = true, toan = true, toanthap = true, sau = true, truoc = true, ben = true, tren = true, cantay = true, povtay = true,
	phanung = true, nhom3 = true, quavaicao = true, vaisat = true, lungrong = true }
local lichSu: { string } = {} -- góc mở đầu của các nhóm gần nhất
local function ghiLichSu(loai: string)
	table.insert(lichSu, 1, loai)
	while #lichSu > 6 do
		table.remove(lichSu)
	end
end
local function chon(ds: { string }, a, b): string
	local hop = {}
	for _, l in ds do
		if (l == "quavai" or HAI_NGUOI[l] or l == "pov" or QUA_VAI_B[l]) and not b then
			continue
		end
		if hienTai and hienTai.a == a and hienTai.loai == l then
			continue
		end
		if #ds > 1 and not CO_BAN[l] and table.find(lichSu, l) then
			continue
		end
		table.insert(hop, l)
	end
	if #hop == 0 then
		return (ds[1] == "quavai" or HAI_NGUOI[ds[1]] or ds[1] == "pov" or QUA_VAI_B[ds[1]]) and "can2" or ds[1]
	end
	local cb, db = {}, {}
	for _, l in hop do
		table.insert(if CO_BAN[l] then cb else db, l)
	end
	if #cb > 0 and #db > 0 then
		return ngauNhien(if RNG:NextNumber() < 0.6 then cb else db)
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
local TAY = { "cam lay", "cam len", "cam chat", "cam do", "cam trung", "lay ", "nhat ", "bam ", "an nut", "mo khoa", "mo hop", "mo ruong",
	"mo nap", "giau ", "trom ", "nhet ", "go phim", "viet ", "doc thu", "lap rap", "van ", "boc ", "rot ", "dem tien", "dua cho", "trao " }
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
	elseif coChu(k, TAY) then
		return "tay"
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
	gian = { "lao", "thap", "nghieng", "laotrung", "laotren" }, soc = { "lao", "sat", "laotrung", "laocheo", "dollyzoom", "zoommat" },
	mung = { "thap", "trung", "sat", "laotrung", "nhom3", "canngucrong", "xoayvong" },
	danh = { "doi", "thap", "trung", "lung", "laothan", "laotren", "satdat", "camtay" }, nga = { "thap", "trung", "laothan", "laotren" },
	nhanh = { "sau", "truoc", "ben", "toanthap", "laothan", "camtay", "truotngang" },
	di = { "truoc", "sau", "lung", "ben", "trung", "quavat", "truotngang" }, hoi = { "sat", "can2", "keora" }, chi = { "lung", "quavai", "doi", "trung", "trungdoi" },
	buon = { "tren", "sat", "quavaicao", "vaisat", "caulen" }, cuoi = { "sat", "thap", "nghieng", "cannghieng", "cannghiengthap", "canngucrong" }, nhin = { "lung", "quavai", "doi", "can2", "pov", "lungrong", "liangang" },
	khac = { "trung", "can2", "thap", "nghieng", "trung34", "trungvong", "thanlenmat", "keora", "liadoc" },
	tay = { "cantay", "povtay", "cantay", "trung34" },
	-- cảm xúc lời thoại
	tucgian = { "lao", "thap", "nghieng", "laotrung", "trungday" }, ngacnhien = { "lao", "sat", "laocheo", "dacta", "zoommat" },
	sohai = { "lao", "sat", "tren", "laocheo", "vaitren", "trungnghieng", "dollyzoom", "camtay" },
	vui = { "thap", "can2", "sat" }, buonthoai = { "tren", "sat", "quavaicao", "vaisat" }, khoc = { "tren", "sat", "quavaicao", "vaisat", "vaitren", "caulen" }, nhamhiem = { "nghieng", "thap", "dayvai", "trungnghieng", "cannghiengthap", "dacta", "nghiengdan" },
	tim = { "sat", "can2" }, thoai = { "can2", "quavai", "lung", "sat", "quavai", "can2", "thap", "doi", "pov", "vaisat", "trung34", "trungdoi" },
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
	{ "^lia ngang sang (.+)$", "liangang" }, { "^lia ngang (.+)$", "liangang" },
	{ "^lia doc tu chan len (.+)$", "liadoc" }, { "^lia tu chan len (.+)$", "liadoc" }, { "^lia doc (.+)$", "liadoc" }, { "^tu chan len (.+)$", "liadoc" },
	{ "^nghieng dan (.+)$", "nghiengdan" }, { "^nghieng tu tu (.+)$", "nghiengdan" },
	{ "^keo lui lo canh (.+)$", "keora" }, { "^keo lui (.+)$", "keora" }, { "^keo ra (.+)$", "keora" },
	{ "^lia vut sang (.+)$", "liavut" }, { "^lia vut (.+)$", "liavut" }, { "^lia nhanh (.+)$", "liavut" },
	{ "^dolly zoom (.+)$", "dollyzoom" }, { "^chong mat (.+)$", "dollyzoom" },
	-- "từ trên cao xoay xuống" và "sát đất ngước rộng" đã bỏ (2026-12-24, người dùng xóa): kịch bản cũ đổi sang toàn cảnh / sát đất ngước
	{ "^tu tren cao xoay xuong (.+)$", "toan" }, { "^tren cao xoay xuong (.+)$", "toan" }, { "^xoay tu tren xuong (.+)$", "toan" },
	{ "^lia tu than len mat (.+)$", "thanlenmat" }, { "^tu than len mat (.+)$", "thanlenmat" }, { "^than len mat (.+)$", "thanlenmat" },
	{ "^cau may len cao (.+)$", "caulen" }, { "^cau may len (.+)$", "caulen" }, { "^cau len (.+)$", "caulen" },
	{ "^may cam tay (.+)$", "camtay" }, { "^cam tay rung (.+)$", "camtay" },
	{ "^truot ngang (.+)$", "truotngang" }, { "^xoay vong 360 (.+)$", "xoayvong" }, { "^xoay vong quanh (.+)$", "xoayvong" }, { "^xoay vong (.+)$", "xoayvong" },
	{ "^toan canh bay vao (.+)$", "toanbay" }, { "^bay vao (.+)$", "toanbay" }, { "^flycam (.+)$", "toanbay" },
	{ "^zoom mat (.+)$", "zoommat" }, { "^zoom phan ung (.+)$", "zoommat" },
	{ "^dac ta mat (.+)$", "dacta" }, { "^dac ta (.+)$", "dacta" }, { "^sat dat nguoc rong (.+)$", "satdat" }, { "^sat dat rong (.+)$", "satdat" },
	{ "^sat dat nguoc (.+)$", "satdat" }, { "^sat dat (.+)$", "satdat" }, { "^qua vat (.+)$", "quavat" }, { "^qua bui cay (.+)$", "quavat" },
	{ "^ron sau vat (.+)$", "quavat" }, { "^phan ung (.+)$", "phanung" },
	{ "^can nguc nghieng thap (.+)$", "cannghiengthap" }, { "^can nguc nghieng (.+)$", "cannghieng" }, { "^can nguc rong (.+)$", "canngucrong" },
	{ "^can ban tay (.+)$", "cantay" }, { "^can tay (.+)$", "cantay" }, { "^ban tay (.+)$", "cantay" },
	{ "^nhin xuong tay (.+)$", "povtay" }, { "^mat nhin tay (.+)$", "povtay" }, { "^pov tay (.+)$", "povtay" },
	{ "^trung ngang nguc (.+)$", "trung34" }, { "^trung chech (.+)$", "trung34" }, { "^trung hai nguoi (.+)$", "trungdoi" }, { "^trung doi mat (.+)$", "trungdoi" },
	{ "^trung nghieng (.+)$", "trungnghieng" }, { "^trung troi vong (.+)$", "trungvong" }, { "^trung vong (.+)$", "trungvong" },
	{ "^trung day cham (.+)$", "trungday" }, { "^trung day vao (.+)$", "trungday" }, { "^day cham (.+)$", "trungday" },
	{ "^nhom ba nguoi (.+)$", "nhom3" }, { "^nhom 3 nguoi (.+)$", "nhom3" }, { "^ca nhom (.+)$", "nhom3" }, { "^nhom (.+)$", "nhom3" },
	{ "^sat mat (.+)$", "sat" }, { "^sat (.+)$", "sat" }, { "^goc thap (.+)$", "thap" }, { "^thap (.+)$", "thap" },
	{ "^qua vai sat nhin xuong (.+)$", "vaisat" }, { "^qua vai sat (.+)$", "vaisat" }, { "^tren vai nhin xuong (.+)$", "vaitren" }, { "^tren vai (.+)$", "vaitren" },
	{ "^day vao sau lung (.+)$", "dayvai" }, { "^day sau lung (.+)$", "dayvai" }, { "^sau lung rong (.+)$", "lungrong" },
	{ "^qua vai nhin xuong (.+)$", "quavaicao" }, { "^nhin xuong (.+)$", "quavaicao" }, { "^qua vai (.+)$", "quavai" }, { "^nghieng (.+)$", "nghieng" },
	{ "^lao vao cheo tren (.+)$", "laocheo" }, { "^lao vao chech tren (.+)$", "laocheo" }, { "^lao cheo tren (.+)$", "laocheo" }, { "^lao chech tren (.+)$", "laocheo" },
	{ "^lao vao mat (.+)$", "lao" }, { "^lao vao trung canh (.+)$", "laotrung" }, { "^lao vao trung (.+)$", "laotrung" },
	{ "^lao vao tu tren (.+)$", "laotren" }, { "^lao vao nua tren (.+)$", "laotren" }, { "^lao vao nua nguoi tren (.+)$", "laotren" }, { "^lao tu tren (.+)$", "laotren" }, { "^zoom tu tren (.+)$", "laotren" },
	{ "^lao vao ca nguoi (.+)$", "laothan" }, { "^lao vao toan than (.+)$", "laothan" },
	{ "^zoom trung (.+)$", "laotrung" }, { "^zoom ca nguoi (.+)$", "laothan" },
	{ "^lao vao (.+)$", "lao" }, { "^zoom (.+)$", "lao" },
	{ "^sau lung (.+)$", "sau" }, { "^duoi theo (.+)$", "sau" }, { "^truoc mat (.+)$", "truoc" }, { "^ben canh (.+)$", "ben" },
	{ "^tren cao (.+)$", "tren" }, { "^trung (.+)$", "trung" }, { "^ca nguoi (.+)$", "trung" },
	{ "^hai nguoi (.+)$", "doi" }, { "^doi thoai (.+)$", "doi" }, { "^nhin theo (.+)$", "lung" }, { "^sau vai (.+)$", "lung" },
	{ "^goc nhin thu nhat (.+)$", "pov" }, { "^nhin thu nhat (.+)$", "pov" }, { "^pov (.+)$", "pov" },
}
local function docCamera(k: string): any
	local tenVat = k:match("^can vat thap (.+)$") or k:match("^can do vat thap (.+)$")
	local loaiVat = if tenVat then "candothap" else nil
	if not tenVat then
		tenVat = k:match("^can vat (.+)$") or k:match("^can do vat (.+)$")
		loaiVat = if tenVat then "cando" else nil
	end
	if tenVat then
		local v = timDoVat(tenVat)
		if v then
			local c = hopVat(v)
			local chu, gan = nil, math.huge
			for _, x in coMat() do
				local d = if c then (x.root.Position - c).Magnitude else 0
				if d < gan then
					chu, gan = x, d
				end
			end
			if chu then
				return { a = chu, loai = loaiVat, giu = true, vat = v }
			end
		end
	end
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
	if k == "toan canh bay vao" or k == "bay vao" or k == "flycam" then
		return { loai = "toanbay", giu = true }
	end
	r = k:match("^toan canh thap (.+)$")
	if r and C.dienVien[r] then
		return { loai = "toanthap", a = C.dienVien[r], giu = true }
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
	if g and g.loai and (g.a or g.loai == "toanthap" or g.loai == "toanbay") then
		-- góc máy đặc biệt viết thẳng trong kịch bản: cắt ngay
		local loaiG = g.loai
		local aG = g.a or (if (loaiG == "toanthap" or loaiG == "toanbay") and hienTai then hienTai.a else nil)
		local bG = if aG and (loaiG == "quavai" or HAI_NGUOI[loaiG] or loaiG == "lung" or loaiG == "toanthap" or loaiG == "pov" or QUA_VAI_B[loaiG]) then canNhat(aG) else nil
		if (loaiG == "liavut" or loaiG == "liangang") and aG then
			-- lia vụt: từ người máy đang quay sang người được gọi tên
			bG = if hienTai and hienTai.a and hienTai.a ~= aG and hienTai.a.model.Parent then hienTai.a else canNhat(aG)
		end
		if HAI_NGUOI[loaiG] and not bG then
			loaiG = "trung"
		elseif (loaiG == "pov" or QUA_VAI_B[loaiG]) and not bG then
			loaiG = "can2"
		end
		cat({ loai = loaiG, a = aG, b = bG, vat = g.vat })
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
	-- đang chia đôi màn hình (C10): máy thật giữ cận người bên trái, khung phụ lo người bên phải
	if hieu.chiaDoi then
		local cd = hieu.chiaDoi
		if not hienTai or hienTai.a ~= cd.a or hienTai.loai ~= "can2" then
			cat({ loai = "can2", a = cd.a })
		end
		for _, l in g do
			if l.loai == "camera" then
				l._daGoiY = true
			end
		end
		return true
	end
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
			cat({ loai = gy.loai or (if gy.a then "can2" else "toan"), a = gy.a, vat = gy.vat })
		end
		return true
	end
	local a = if noi then noi.ai else hd.ai
	-- cú máy chạy đang dở (kéo lùi, thân lên mặt, xoay vòng...): chạy cho hết rồi mới đổi góc
	if not goiY and hienTai and CHAY_LAU[hienTai.loai] and conLaiChay(hienTai) > 0.25
		and (hienTai.a == a or hienTai.loai == "toanbay" or hienTai.loai == "thangtren") then
		return true
	end
	if M._giuCoSo then
		M._giuCoSo = false
		return true
	end
	local gy = goiY
	goiY = nil
	-- độ dài dự kiến của nhóm (giọng đọc câu thoại / lệnh Chờ); nil = chỉ có hành động, không biết trước
	local duKien: number? = nil
	if C.doDaiNhom then
		local ok, v = pcall(C.doDaiNhom, g)
		duKien = if ok then v else nil
	end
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
		ds = if gy.loai then { gy.loai } else { "can2", "sat", "quavai" }
		b = a
	elseif gy and gy.loai then
		ds = { gy.loai }
	elseif M._moCanh then
		ds = { "toanbay", "toan", "toanthap" } -- D7: vào bối cảnh mới có thể bay vào như flycam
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
	local moCanh = M._moCanh
	M._moCanh = false
	local loai = chon(ds, chuThe, b)
	local m = { loai = loai, a = chuThe, b = if loai == "quavai" or loai == "toanthap" or loai == "pov" or QUA_VAI_B[loai] then (b or canNhat(chuThe)) else b, noi = noi ~= nil and chuThe == a, vat = if gy then gy.vat else nil }
	-- cảnh trước đang quay người khác (người vừa nói): đổi người nói thì có lúc LIA VỤT sang (B2) hoặc
	-- cho TIẾNG ĐI TRƯỚC HÌNH (C5, J-cut): giữ hình người cũ đang nghe 0,45 giây rồi mới cắt sang người nói
	local truocA = if hienTai and hienTai.a and hienTai.a ~= chuThe and hienTai.a.model.Parent then hienTai.a else nil
	local xx = RNG:NextNumber()
	local treCat = 0
	if noi and not gy and not moCanh and truocA and truocA == nghe and chuThe == a then
		if xx < 0.2 and not table.find(lichSu, "liavut") and (truocA.root.Position - chuThe.root.Position).Magnitude < 25 then
			m.loai, m.b = "liavut", truocA
		elseif xx < 0.55 then
			treCat = 0.45
		end
	elseif gy and (m.loai == "liavut" or m.loai == "liangang") then
		m.b = truocA or canNhat(chuThe)
	end
	-- D4: cận tay mà đồ đang cầm to (trứng to gần bằng người, đội trên đầu) -> cận đồ vật thấp thấy cả chủ nhân
	if TAY_LAU[m.loai] and C.doCam then
		local ok, v = pcall(C.doCam, m.a)
		if ok and v then
			local _, R = hopVat(v)
			if R > 1.75 then
				m.loai, m.vat = "candothap", v
			end
		end
	end
	-- D5: câu thoại ngắn hơn cú máy chạy -> máy chạy nhanh hơn để tới đích trước khi cắt
	if duKien and CHAY_LAU[m.loai] and m.loai ~= "xoayvong" and m.loai ~= "liavut" and CHAY_LAU[m.loai] > duKien - 0.1 then
		m.nhanh = math.clamp(CHAY_LAU[m.loai] / math.max(duKien - 0.15, 0.4), 1, 3)
	end
	-- cùng người, vừa cắt chưa tới 0,5 giây và góc vẫn hợp: giữ nguyên, khỏi cắt chớp nhoáng
	local vuaCat = hienTai and hienTai.a == chuThe and os.clock() - lanCat < 0.5 and table.find(ds, hienTai.loai)
	if not vuaCat then
		ghiLichSu(m.loai)
		-- C6 CẮT KHỚP ĐỘNG TÁC: đánh / ngã: mở bằng khung rộng, cắt sang góc chính GIỮA động tác (0,35 giây)
		local khop = hd and not noi and not gy and (loaiHD == "danh" or loaiHD == "nga") and not M.chiDanCanh
			and m.loai ~= "trung" and m.loai ~= "doi"
		if khop then
			cat({ loai = if b and b.model.Parent then "doi" else "trung", a = chuThe, b = b })
			task.delay(0.35, function()
				if token == toi and M.bat and not C.camKhoa() then
					cat(m)
				end
			end)
		elseif treCat > 0 and not M.chiDanCanh then
			task.delay(treCat, function()
				if token == toi and M.bat and not C.camKhoa() then
					cat(m)
				end
			end)
		else
			cat(m)
		end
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
		local batDauNhom = os.clock()
		-- C3 CẮT NHỊP THEO LỜI THOẠI: biết độ dài giọng thì cắt theo kế hoạch: câu ngắn (< 3,2 giây) giữ một cảnh;
		-- câu vừa thì 1 cảnh phản ứng giữa câu; câu dài thì phản ứng rồi quay lại người nói
		local keHoach: { number }? = nil
		if noi and duKien then
			keHoach = if duKien < 3.2 then {} elseif duKien < 5 then { duKien * 0.5 } else { duKien * 0.42, duKien * 0.75 }
		end
		while true do
			if keHoach then
				local moc = keHoach[lan + 1]
				if not moc then
					return
				end
				task.wait(math.max(0.05, batDauNhom + moc - os.clock()))
			else
				task.wait(M.nhip * (0.75 + math.random() * 0.5))
			end
			if token ~= toi or not M.bat or C.camKhoa() then
				return
			end
			-- D5: cú máy còn đang chạy dở thì chờ chạy xong mới cắt (không cắt ngang lúc máy đang trượt)
			local con = conLaiChay(hienTai)
			if con > 0 then
				task.wait(con + 0.1)
				if token ~= toi or not M.bat or C.camKhoa() then
					return
				end
			end
			lan += 1
			local moi: any
			-- sau hành động mạnh: cắt sang người đứng xem (lần 1 người gần nhất, lần 2 người kế tiếp)
			local xem = {}
			if not noi and lan <= 2 and PHAN_UNG_SAU[loaiHD or ""] then
				for _, x in coMat() do
					if x ~= a and x ~= b and (x.root.Position - a.root.Position).Magnitude < 40 then
						table.insert(xem, x)
					end
				end
				table.sort(xem, function(p, q)
					return (p.root.Position - a.root.Position).Magnitude < (q.root.Position - a.root.Position).Magnitude
				end)
			end
			if xem[lan] then
				moi = { loai = "phanung", a = xem[lan] }
				-- D8: người xem quay mặt về phía sự việc trước khi máy cắt sang họ (đang bận làm gì thì thôi)
				local x = xem[lan]
				if C.quayVe and not ((x :: any)._ddLam and (x :: any)._ddLam > 0) then
					task.spawn(pcall, C.quayVe, x, a.root.Position, 0.2)
					task.wait(0.22)
					if token ~= toi or not M.bat or C.camKhoa() then
						return
					end
				end
			elseif noi and nghe and lan % 2 == 1 then
				-- cảnh phản ứng của người nghe (qua vai người nói hoặc cận mặt)
				local l2 = chon({ "quavai", "lung", "can2", "sat", "pov" }, nghe, a)
				moi = { loai = l2, a = nghe, b = a }
			elseif loaiHD == "nhanh" or loaiHD == "di" then
				moi = { loai = chon(GOC_THEO[loaiHD], a, b), a = a, b = b }
			else
				local nguon = if noi then (GOC_THEO[gocCx(noi.cx) or ""] or GOC_THEO.thoai) else (GOC_THEO[loaiHD or "khac"] or GOC_THEO.khac)
				-- sau cảnh "lao" thì không lao tiếp
				local bo = {}
				for _, x in nguon do
					if not LAO_LAU[x] then
						table.insert(bo, x)
					end
				end
				if #bo == 0 then
					bo = { "can2", "thap" }
				end
				moi = { loai = chon(bo, chuThe, b or nghe), a = chuThe, b = b or nghe, noi = noi ~= nil and chuThe == a }
			end
			if (moi.loai == "quavai" or HAI_NGUOI[moi.loai] or moi.loai == "pov" or QUA_VAI_B[moi.loai]) and not moi.b then
				moi.loai = "can2"
			end
			cat(moi)
		end
	end)
	return true
end

---------------------------------------------------------------- dựng phim ngay trong máy (2026-12-24, user duyệt C1-C11)
-- (biến hieu khai báo ở đầu file: cat() cần biết để nối cú vụt)
local function guiTren(ten: string, thuTu: number?): ScreenGui
	-- lớp riêng: thẻ chữ nằm TRÊN màn đen của DaoDien (10) -> hiện được cả lúc đang đen sau CUT
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local g = pg:FindFirstChild(ten) :: ScreenGui?
	if not g then
		local moi = Instance.new("ScreenGui")
		moi.Name = ten
		moi.IgnoreGuiInset = true
		moi.ResetOnSpawn = false
		moi.DisplayOrder = thuTu or 12
		moi.Parent = pg
		g = moi
	end
	return g :: ScreenGui
end
-- khung 16:9 giữa màn hình = đúng phần video được cắt ra (cửa sổ Studio thường rộng hơn 16:9)
local function vungQuay(g: ScreenGui): Frame
	local f = g:FindFirstChild("VungQuay") :: Frame?
	if not f then
		local moi = Instance.new("Frame")
		moi.Name = "VungQuay"
		moi.BackgroundTransparency = 1
		moi.AnchorPoint = Vector2.new(0.5, 0.5)
		moi.Position = UDim2.fromScale(0.5, 0.5)
		moi.Size = UDim2.fromScale(1, 1)
		local tl = Instance.new("UIAspectRatioConstraint")
		tl.AspectRatio = 16 / 9
		tl.AspectType = Enum.AspectType.FitWithinMaxSize
		tl.Parent = moi
		moi.Parent = g
		f = moi
	end
	return f :: Frame
end

-- hậu xử lý khung máy: đứng hình (C1), máy vụt (C4), chia đôi màn hình (C10: người bên trái nằm ở 1/4 khung)
local tinhCam0 = M.tinhCam
function M.tinhCam(m): CFrame?
	if hieu.dongBang then
		return hieu.dongBang
	end
	local cf = tinhCam0(m)
	if not cf then
		return nil
	end
	local t = os.clock()
	if t >= (m._anLuc or 0) and (m.a or m.loai == "toanbay") then
		m._anLuc = t + 0.1
		local dg, bg = canThay(m, cf.Position)
		pcall(anCheMay, cf, dg, bg, if m.vatTruoc then m.vatTruoc else m.vat)
	end
	if t - hieu.vutRa < 0.22 then
		local k = (t - hieu.vutRa) / 0.22
		cf = cf * CFrame.Angles(0, -hieu.vutHuong * k * k * 1.3, 0)
	elseif t - hieu.vutVao < 0.2 then
		local k = 1 - (t - hieu.vutVao) / 0.2
		cf = cf * CFrame.Angles(0, hieu.vutHuong * k * k * 1.1, 0)
	end
	if hieu.chiaDoi then
		local vs = camera.ViewportSize
		local tanN = math.tan(math.rad(camera.FieldOfView / 2)) * math.min(vs.X / math.max(vs.Y, 1), 16 / 9)
		cf = cf * CFrame.Angles(0, -math.atan(tanN * 0.5), 0)
	end
	return cf
end

-- C1 ĐỨNG HÌNH GIỚI THIỆU: cận nhân vật, hình dừng + nhạt màu, thẻ tên vàng trượt vào, rồi chạy tiếp
function M.gioiThieu(a, ten: string, phu: string?)
	if not (a and a.model.Parent) then
		return
	end
	if M.bat and not C.camKhoa() then
		cat({ loai = "sat", a = a })
	end
	task.wait(0.35)
	hieu.dongBang = camera.CFrame
	local dung = {}
	for _, x in C.danhSach do
		local hum = x.model:FindFirstChildOfClass("Humanoid")
		local an = hum and hum:FindFirstChildOfClass("Animator")
		if an then
			for _, tr in an:GetPlayingAnimationTracks() do
				table.insert(dung, { tr, tr.Speed })
				tr:AdjustSpeed(0)
			end
		end
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "DungHinh"
	cc.Parent = Lighting
	tw(cc, { Saturation = -0.65, Brightness = 0.03 }, 0.12)
	local g = vungQuay(guiTren("TheTen", 7))
	local the = Instance.new("Frame")
	the.BorderSizePixel = 0
	the.BackgroundColor3 = Color3.fromRGB(255, 214, 10)
	the.AnchorPoint = Vector2.new(0, 1)
	the.Size = UDim2.fromScale(0.5, 0.17)
	the.Position = UDim2.fromScale(-0.6, 0.88)
	the.Rotation = -3
	local vienThe = Instance.new("UIStroke")
	vienThe.Thickness = 4
	vienThe.Parent = the
	local lTen = Instance.new("TextLabel")
	lTen.BackgroundTransparency = 1
	lTen.Size = UDim2.fromScale(0.4, 0.8)
	lTen.Position = UDim2.fromScale(0.04, 0.1)
	lTen.Font = Enum.Font.FredokaOne
	lTen.TextScaled = true
	lTen.TextXAlignment = Enum.TextXAlignment.Left
	lTen.TextColor3 = Color3.fromRGB(20, 20, 20)
	lTen.Text = string.upper(ten)
	lTen.Parent = the
	if phu and phu ~= "" then
		local lPhu = Instance.new("TextLabel")
		lPhu.BackgroundTransparency = 1
		lPhu.Size = UDim2.fromScale(0.52, 0.5)
		lPhu.Position = UDim2.fromScale(0.45, 0.25)
		lPhu.Font = Enum.Font.GothamBold
		lPhu.TextScaled = true
		lPhu.TextXAlignment = Enum.TextXAlignment.Left
		lPhu.TextColor3 = Color3.fromRGB(20, 20, 20)
		lPhu.Text = phu
		lPhu.Parent = the
	end
	the.Parent = g
	tw(the, { Position = UDim2.fromScale(0.03, 0.88) }, 0.22, Enum.EasingStyle.Back)
	task.wait(1.35)
	tw(the, { Position = UDim2.fromScale(-0.6, 0.88) }, 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tw(cc, { Saturation = 0, Brightness = 0 }, 0.15)
	task.wait(0.18)
	for _, x in dung do
		pcall(function()
			x[1]:AdjustSpeed(x[2])
		end)
	end
	hieu.dongBang = nil
	the:Destroy()
	cc:Destroy()
end

-- vệt quét ngang (máy vụt): vạch trắng mờ chạy ngang màn hình
local function vetNgang(tg: number, huong: number)
	local f = khung("VetNgang")
	for _ = 1, 18 do
		local v = Instance.new("Frame")
		v.BorderSizePixel = 0
		v.BackgroundColor3 = Color3.new(1, 1, 1)
		v.BackgroundTransparency = 0.45 + math.random() * 0.3
		v.AnchorPoint = Vector2.new(0.5, 0.5)
		local y = math.random()
		v.Size = UDim2.fromScale(0.4 + math.random() * 0.8, 0.006 + math.random() * 0.03)
		v.Position = UDim2.fromScale(if huong > 0 then -0.6 else 1.6, y)
		v.Parent = f
		tw(v, { Position = UDim2.fromScale(if huong > 0 then 1.6 else -0.6, y) }, tg * (0.6 + math.random() * 0.4), Enum.EasingStyle.Linear)
	end
	suot(f, tg + 0.1)
end

-- C4 CHUYỂN CẢNH VỤT: máy quét ngang thật nhanh, nhòe hết (0,22 giây) -> cảnh sau quét vào từ phía kia
function M.vut()
	hieu.vutHuong = if math.random() < 0.5 then 1 else -1
	hieu.vutRa = os.clock()
	local bl = Instance.new("BlurEffect")
	bl.Name = "VutNhoe"
	bl.Size = 0
	bl.Parent = Lighting
	tw(bl, { Size = 30 }, 0.18)
	vetNgang(0.4, hieu.vutHuong)
	task.wait(0.22)
	hieu.vutCho = true
	tw(bl, { Size = 0 }, 0.22)
	task.delay(0.3, function()
		bl:Destroy()
	end)
end

-- C8 THẺ THỜI GIAN / ĐỊA ĐIỂM: nền tối mờ + chữ to giữa màn hình (hiện cả trên màn đen)
function M.the(chu: string, giay: number?)
	local g = guiTren("TheChu", 12)
	local nen = Instance.new("Frame")
	nen.BorderSizePixel = 0
	nen.BackgroundColor3 = Color3.new(0, 0, 0)
	nen.BackgroundTransparency = 1
	nen.Size = UDim2.fromScale(1, 1)
	nen.Parent = g
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.45)
	l.Size = UDim2.fromScale(0.82, 0.2)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextTransparency = 1
	l.Text = chu
	local vl = Instance.new("UIStroke")
	vl.Thickness = 5
	vl.Transparency = 1
	vl.Parent = l
	local sc = Instance.new("UIScale")
	sc.Scale = 1.3
	sc.Parent = l
	l.Parent = vungQuay(g)
	tw(nen, { BackgroundTransparency = 0.5 }, 0.15)
	tw(l, { TextTransparency = 0 }, 0.15)
	tw(vl, { Transparency = 0 }, 0.15)
	tw(sc, { Scale = 1 }, 0.25, Enum.EasingStyle.Back)
	task.wait(giay or 1.3)
	tw(nen, { BackgroundTransparency = 1 }, 0.2)
	tw(l, { TextTransparency = 1 }, 0.2)
	tw(vl, { Transparency = 1 }, 0.2)
	task.wait(0.22)
	nen:Destroy()
	l:Destroy()
end

-- C11 HỒI TƯỞNG: chớp + nhòe (gợn) khi vào/ra; trong hồi tưởng màu nâu cũ, tối viền (tool thêm tiếng vọng cho thoại)
function M.hoiTuong(bat: boolean)
	local bl = Instance.new("BlurEffect")
	bl.Size = 0
	bl.Parent = Lighting
	tw(bl, { Size = 22 }, 0.2)
	M.chop(Color3.fromRGB(255, 246, 225), 0.7)
	task.wait(0.22)
	local cu = Lighting:FindFirstChild("HoiTuong")
	local vienCu = manHinh():FindFirstChild("VienHoiTuong")
	if bat then
		local cc = (cu or Instance.new("ColorCorrectionEffect")) :: ColorCorrectionEffect
		cc.Name = "HoiTuong"
		cc.TintColor = Color3.fromRGB(255, 222, 170)
		cc.Saturation = -0.75
		cc.Contrast = 0.12
		cc.Brightness = 0.02
		cc.Parent = Lighting
		if not vienCu then
			local f = khung("VienHoiTuong")
			for _, c in { { UDim2.fromScale(1, 0.25), UDim2.fromScale(0, 0), 90 }, { UDim2.fromScale(1, 0.25), UDim2.fromScale(0, 0.75), -90 },
				{ UDim2.fromScale(0.2, 1), UDim2.fromScale(0, 0), 0 }, { UDim2.fromScale(0.2, 1), UDim2.fromScale(0.8, 0), 180 } } do
				local e = Instance.new("Frame")
				e.BorderSizePixel = 0
				e.Size = c[1]
				e.Position = c[2]
				e.BackgroundColor3 = Color3.fromRGB(40, 22, 8)
				e.BackgroundTransparency = 0.3
				local gd = Instance.new("UIGradient")
				gd.Rotation = c[3]
				gd.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
				gd.Parent = e
				e.Parent = f
			end
		end
	else
		if cu then
			cu:Destroy()
		end
		if vienCu then
			vienCu:Destroy()
		end
	end
	hieu.hoiTuong = bat
	tw(bl, { Size = 0 }, 0.25)
	task.wait(0.25)
	bl:Destroy()
end

-- C10 CHIA ĐÔI MÀN HÌNH: bên trái máy thật quay a; bên phải là khung phụ (ViewportFrame) quay b ở nơi khác:
-- bản sao b + cảnh vật quanh b, mỗi khung hình chép tư thế + khuôn mặt từ b thật; lời thoại b hiện ở khung phụ
function M.chiaDoiTat()
	local c = hieu.chiaDoi
	if not c then
		return
	end
	hieu.chiaDoi = nil
	pcall(function()
		c.conn:Disconnect()
	end)
	pcall(function()
		c.g:Destroy()
	end)
end
local function banSao(x: Instance): Instance?
	local cu = {}
	for _, d in x:GetDescendants() do
		cu[d] = d.Archivable
		d.Archivable = true
	end
	local cuX = x.Archivable
	x.Archivable = true
	local ok, c = pcall(function()
		return x:Clone()
	end)
	x.Archivable = cuX
	for d, v in cu do
		pcall(function()
			d.Archivable = v
		end)
	end
	return if ok then c else nil
end
function M.chiaDoi(a, b)
	M.chiaDoiTat()
	if not (a and b and a.model.Parent and b.model.Parent) then
		return
	end
	local g = vungQuay(guiTren("ChiaDoi", 5))
	local khungP = Instance.new("Frame")
	khungP.BorderSizePixel = 0
	khungP.Size = UDim2.fromScale(0.5, 1)
	khungP.Position = UDim2.fromScale(0.5, 0)
	khungP.BackgroundColor3 = Color3.fromRGB(150, 205, 255)
	khungP.ClipsDescendants = true
	khungP.Parent = g
	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundColor3 = Color3.fromRGB(150, 205, 255)
	vp.Ambient = Color3.fromRGB(165, 165, 165)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = -Lighting:GetSunDirection()
	vp.Parent = khungP
	local wm = Instance.new("WorldModel")
	wm.Parent = vp
	local camP = Instance.new("Camera")
	camP.FieldOfView = 64
	camP.Parent = vp
	vp.CurrentCamera = camP
	-- bản sao b: ghép từng khối thật <-> khối sao theo thứ tự con cháu (bản sao giữ nguyên cây)
	local sao = banSao(b.model) :: Model?
	local cap, capMat = {}, {}
	if sao then
		local that, sd = b.model:GetDescendants(), sao:GetDescendants()
		for i, d in that do
			local s2 = sd[i]
			if s2 and s2.ClassName == d.ClassName and s2.Name == d.Name then
				if d:IsA("BasePart") then
					(s2 :: BasePart).Anchored = true;
					(s2 :: BasePart).CanCollide = false
					cap[d] = s2
				elseif d:IsA("Decal") then
					capMat[d] = s2
				end
			end
			if s2 and (s2:IsA("BaseScript") or s2:IsA("ModuleScript") or s2:IsA("BillboardGui")) then
				s2:Destroy()
			end
		end
		sao.Parent = wm
	end
	-- cảnh vật quanh b (tối đa 1500 khối) + sàn cỏ nếu b đứng trên địa hình (Terrain không chép được)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local bo = {}
	for _, x in C.danhSach do
		table.insert(bo, x.model)
	end
	op.FilterDescendantsInstances = bo
	local n = 0
	for _, p in workspace:GetPartBoundsInRadius(b.root.Position, 80, op) do
		if n >= 1500 then
			break
		end
		if p.Transparency < 1 and not p:IsA("Terrain") then
			local c = banSao(p) :: BasePart?
			if c then
				for _, con in c:GetChildren() do
					if not (con:IsA("Decal") or con:IsA("Texture") or con:IsA("SurfaceAppearance") or con:IsA("SpecialMesh")) then
						con:Destroy()
					end
				end
				c.Anchored = true
				c.Parent = wm
				n += 1
			end
		end
	end
	local tia = RaycastParams.new()
	tia.FilterType = Enum.RaycastFilterType.Exclude
	tia.FilterDescendantsInstances = bo
	local kq = workspace:Raycast(b.root.Position, Vector3.new(0, -40, 0), tia)
	if kq and kq.Instance:IsA("Terrain") then
		local san = Instance.new("Part")
		san.Anchored = true
		san.Size = Vector3.new(600, 1, 600)
		san.Position = kq.Position - Vector3.new(0, 0.5, 0)
		san.Color = Color3.fromRGB(96, 168, 64)
		san.Material = Enum.Material.Grass
		san.Parent = wm
	end
	-- lời thoại của b (bong bóng thật nằm trong workspace, khung phụ không vẽ được)
	local loi = Instance.new("Frame")
	loi.AnchorPoint = Vector2.new(0.5, 0)
	loi.Position = UDim2.fromScale(0.5, 0.06)
	loi.Size = UDim2.fromScale(0.86, 0.16)
	loi.BackgroundColor3 = Color3.new(1, 1, 1)
	loi.Visible = false
	Instance.new("UICorner", loi).CornerRadius = UDim.new(0, 18)
	local vl = Instance.new("UIStroke")
	vl.Thickness = 3
	vl.Parent = loi
	local loiChu = Instance.new("TextLabel")
	loiChu.BackgroundTransparency = 1
	loiChu.Size = UDim2.new(1, -24, 1, -12)
	loiChu.Position = UDim2.fromOffset(12, 6)
	loiChu.Font = Enum.Font.GothamBold
	loiChu.TextScaled = true
	loiChu.TextWrapped = true
	loiChu.TextColor3 = Color3.fromRGB(25, 25, 25)
	loiChu.Parent = loi
	loi.Parent = khungP
	-- vạch trắng chia đôi
	local vach = Instance.new("Frame")
	vach.BorderSizePixel = 0
	vach.BackgroundColor3 = Color3.new(1, 1, 1)
	vach.AnchorPoint = Vector2.new(0.5, 0)
	vach.Position = UDim2.fromScale(0.5, 0)
	vach.Size = UDim2.new(0, 8, 1, 0)
	vach.Parent = g
	local mCamP = { loai = "can2", a = b, ben = 1, t0 = os.clock() }
	local conn = RunService.RenderStepped:Connect(function()
		for d, s2 in cap do
			if d.Parent then
				s2.CFrame = d.CFrame
				s2.Transparency = math.max(d.Transparency, d.LocalTransparencyModifier)
			end
		end
		for d, s2 in capMat do
			s2.Texture = d.Texture
			s2.Transparency = d.Transparency
			pcall(function()
				s2.TextureContent = d.TextureContent
			end)
		end
		local cf = dungGoc(mCamP, 0, 0)
		if cf then
			camP.CFrame = cf
		end
		local bb = b.head:FindFirstChild("BongThoai")
		local kh = bb and bb:FindFirstChild("Khung")
		local chu = kh and kh:FindFirstChild("Chu") :: TextLabel?
		loi.Visible = bb ~= nil and (bb :: BillboardGui).Enabled and chu ~= nil
		if chu then
			loiChu.Text = chu.Text
			loiChu.MaxVisibleGraphemes = chu.MaxVisibleGraphemes
		end
	end)
	hieu.chiaDoi = { a = a, b = b, g = g, conn = conn }
	if M.bat and not C.camKhoa() then
		cat({ loai = "can2", a = a })
	end
end

-- D4: cảnh cận tay đang quay ai (DaoDien đưa đồ nhỏ đang cầm xuống giữa hai tay suốt cảnh đó)
function M.tayDangQuay(): any
	local m = hienTai
	if m and TAY_LAU[m.loai] and m.a and m.a.model.Parent then
		return m.a
	end
	return nil
end
M.banTay = banTay

function M.khoiTao(ctx)
	C = ctx
end

return M
