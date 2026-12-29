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
local GOC_MOI: { [string]: any } = {} -- 32 góc máy mới (thân ở mục "32 GÓC MÁY MỚI")
local G: any = {} -- bộ máy của các góc mới
local ranhNguoi: (any) -> boolean -- đang rảnh, đứng yên (= ranhQuay)
local quayVao: (any, any) -> () -- hai người quay mặt vào nhau (= quayVaoNhau)

M.bat = true -- đạo diễn tự động (Camera: đạo diễn tắt / đạo diễn bật)
M.nhip = 2.1 -- số giây trung bình của một cảnh (Camera: nhịp nhanh / vừa / chậm)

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
		if a.coMat and not a._an and a.model.Parent then -- _an: đã "biến mất" / vắng mặt, máy không quay vào chỗ trống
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
-- tên nhân vật xuất hiện trong câu (để biết "nhìn Nam", "đấm Khoa"...)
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
local FOV = { satgan = 78, sat = 62, can2 = 64, thap = 68, nghieng = 64, trung = 66, quavai = 38, lao = 52, laotrung = 56, laothan = 62, laotren = 58, laocheo = 52, sau = 68, truoc = 66,
	ben = 62, toan = 60, toanthap = 64, tren = 62, doi = 60, lung = 32, pov = 40, quavaicao = 48, vaisat = 52, vaitren = 56, lungrong = 50, dayvai = 58,
	trung34 = 50, trungdoi = 55, trungnghieng = 52, trungvong = 50, nhom3 = 60, trungday = 50, cantay = 42, povtay = 62, cannghieng = 68, cannghiengthap = 68, canngucrong = 68,
	cando = 45, candothap = 50, dacta = 40, satdat = 44, satdatrong = 72, quavat = 50, phanung = 60,
	liangang = 50, liadoc = 55, nghiengdan = 55, keora = 60, liavut = 50, dollyzoom = 60, thangtren = 50, thanlenmat = 50, caulen = 60, truotngang = 55, xoayvong = 55,
	camtay = 64, toanbay = 60, zoommat = 62, canguoi = 58 }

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
local function trongNguoi(pos: Vector3, chi: any?): boolean -- chi: chỉ xét một người (người ở SAU ống kính không lọt vào hình)
	local ds = {}
	for _, a in (if chi then { chi } else coMat()) do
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
local function soChe(cf: CFrame, diem: { Vector3 }, bo: { Instance }, chi: any?): number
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
	if trongNguoi(cam, chi) then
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
local tayXong: (any) -> boolean -- đã qua khung cận tay chưa (thân hàm ở dưới banTay)
local HAI_NGUOI = { doi = true, trungdoi = true }
-- CẬN TAY -> TRUNG (2026-12-24, user duyệt cách A và D): giữ khung tay chừng ấy giây rồi CẮT sang trung cảnh ngang ngực
--  cantay: máy sát trước bàn tay, hơi cao nhìn xuống (mặt bị cắt mép trên)
--  povtay: máy ở ngay mắt nhân vật nhìn xuống hai tay (góc nhìn thứ nhất)
local TAY_LAU = { cantay = 0.8, povtay = 0.8 }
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
-- 2026-12-25 (user: "không quay ngang nhân vật, học kênh Zoomy"): trước đây góc máy tính theo hướng THÂN, mà đầu hay
-- ngoảnh sang hướng khác -> máy đặt "trước mặt" lại ra mặt nghiêng. Giờ tính theo hướng ĐẦU, bám êm theo đầu.
local function huongDau(a): Vector3
	if a.trangThai == "nam" or luoiMoHinh(a) then
		return huongMat(a)
	end
	local lv = phang(a.head.CFrame.LookVector)
	-- đầu gập sâu (thì thầm, cúi gằm): hướng phẳng của đầu bị lật ngược ra sau gáy -> theo thân
	return if lv.Magnitude > 0.6 and a.head.CFrame.UpVector.Y > 0.35 then lv.Unit else huongMat(a)
end
local THEO_THAN = { truoc = true, sau = true, ben = true, truotngang = true, toanthap = true }
local function huongQuay(m): Vector3
	local a = m.a
	if THEO_THAN[m.loai] then
		return huongMat(a)
	end
	local nay = huongDau(a)
	local now = os.clock()
	if not m._f or M.chiDanCanh then
		m._f, m._fLuc = nay, now
		return nay
	end
	local dt = now - m._fLuc
	if dt < 0.004 then
		return m._f
	end
	m._fLuc = now
	local cu = m._f :: Vector3
	local lech = math.deg(math.acos(math.clamp(cu:Dot(nay), -1, 1)))
	local dau = now - (m.t0 or now) < 0.7 -- vừa cắt: nhân vật còn đang xoay về phía người nghe, bám nhanh
	if lech > 70 and now - (m._fCat or -9) > 0.3 then
		-- nhân vật quay lưng đi hướng khác: đổi máy sang trước mặt ngay (như một cú cắt), rồi bám nhanh cho tới khi họ xoay xong
		m._f, m._fCat = nay, now
		return nay
	end
	dau = dau or now - (m._fCat or -9) < 0.45
	if lech > 16 then
		m._fTheo = true
	elseif lech < 4 then
		m._fTheo = false
	end
	if dau or m._fTheo then
		local chieu = if cu:Cross(nay).Y >= 0 then 1 else -1
		m._f = xoayY(cu, chieu * lech * math.min(1, dt * (if dau then 22 else 5)))
	end
	return m._f
end
-- cúi đầu bao nhiêu (0..1): máy hạ thấp theo để vẫn thấy mặt, không quay đỉnh đầu
local function cuiDau(m): number
	local a = m.a
	if a.trangThai == "nam" or luoiMoHinh(a) then
		return 0
	end
	local x = math.clamp((-a.head.CFrame.LookVector.Y - 0.22) / 0.5, 0, 1)
	m._cui = if m._cui then m._cui + (x - m._cui) * 0.04 else x
	return m._cui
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
tayXong = function(m): boolean
	if not m._tayXong and m.a and m.a.model.Parent and ((if M.chiDanCanh then 0 else (os.clock() - (m.t0 or os.clock())) * (m.nhanh or 1)) >= TAY_LAU[m.loai] or banTay(m.a).Y > m.a.head.Position.Y - 1) then
		m._tayXong = true -- giơ tay cao ngang mặt thì đồ đang cầm che mặt: cắt ngay sang trung cảnh
	end
	return m._tayXong == true
end
local TRUNG_VONG_LAU, TRUNG_DAY_LAU = 2.4, 3
local QUA_VAI_B = { quavaicao = true, vaisat = true, vaitren = true, lungrong = true, dayvai = true }
local POV_LAU = 2.4 -- góc nhìn thứ nhất: giây máy tiến từ sau đầu người nghe lại gần
local LAO_LAU = { lao = 0.3, laotrung = 0.3, laothan = 0.38, laotren = 0.3, laocheo = 0.3 } -- giây máy lao của 3 cỡ lao vào
local DON_LAU = 2.4 -- giây máy chạy (khởi động chậm, giữ nửa lưng một nhịp, rồi êm dần lúc tới)
local function laDon(m): boolean
	local a, b = m.a, m.b
	if not M.donMayQuaLung or m.loai ~= "toanthap" or not (a and b and a.model.Parent and b.model.Parent) then
		return false
	end
	local kc = phang(a.root.Position - b.root.Position).Magnitude
	return kc > 1.5 and kc < 24
end
-- CÚ MÁY CHẠY (2026-12-24, user duyệt B1-B9 + D7): giây máy chạy hết cú
--  keora: kéo lùi lộ cảnh · liavut: lia vụt sang người nói · dollyzoom: chóng mặt · thangtren: từ trên cao xoay xuống
--  thanlenmat: lia từ thân lên mặt · caulen: cẩu máy lên cao · camtay: máy cầm tay (rung, không hết)
--  truotngang: trượt ngang · xoayvong: xoay vòng 360° · toanbay: toàn cảnh bay vào (flycam) · zoommat: zoom phản ứng
local CHAY_LAU = { liangang = 1, liadoc = 1.1, nghiengdan = 3, keora = 3, liavut = 0.6, dollyzoom = 2.5, thangtren = 3.6, thanlenmat = 1.2, caulen = 3, truotngang = 3,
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

-- KHUNG HAI NGƯỜI (2026-12-25): không đứng vuông góc nữa (ra hai mặt nghiêng); máy chếch 40 độ về phía mặt người chính,
-- người kia ở mép khung gần máy. Hai người đứng cạnh nhau cùng nhìn một hướng: đứng trước mặt cả hai.
local function huongHai(m, f: Vector3, d: Vector3, quay: number): Vector3
	local ben = m.ben or 1
	if f:Dot(d) > 0.3 then
		return xoayY(d, ben * 55 + quay)
	end
	return xoayY(f, ben * 12 + quay)
end

-- dựng khung hình theo loại cảnh; lech = góc xoay thêm (độ), nang = nâng máy (stud)
-- NGƯỜI NẰM / NGÃ: thử 36 hướng quanh đầu, chọn hướng thấy MẶT rõ nhất mà chân tay thân của chính người đó
-- không chắn (người ngã chúi, chân giơ lên trời thì quay từ phía chân chỉ thấy chân). Giữ hướng cũ khi còn thoáng.
local tiaNam = RaycastParams.new()
tiaNam.FilterType = Enum.RaycastFilterType.Include
local function namHuong(m): Vector3
	local a = m.a
	if m._namH and os.clock() < m._namLuc then
		return m._namH
	end
	m._namLuc = os.clock() + 1.5
	local hc, sz = a.head.CFrame, a.head.Size
	local h = hc.Position
	local mat = h + hc.LookVector * sz.Z * 0.5
	local diem = { mat, mat + hc.UpVector * sz.Y * 0.3, mat - hc.UpVector * sz.Y * 0.3, mat + hc.RightVector * sz.X * 0.3, mat - hc.RightVector * sz.X * 0.3 }
	tiaNam.FilterDescendantsInstances = { a.model }
	local function cham(d: Vector3): (number, number)
		local cam = h + d * 5
		local che = 0
		for _, p in diem do
			local kq = workspace:Raycast(cam, p - cam, tiaNam)
			if kq and kq.Instance ~= a.head and (kq.Position - h).Magnitude > sz.Magnitude * 0.62 then
				che += 1
			end
		end
		return hc.LookVector:Dot(d) * 1.4 - che * 0.6 - math.max(d.Y - 0.5, 0) * 0.6, che
	end
	local tot, diemTot = m._namH, -math.huge
	if tot then
		local d, che = cham(tot)
		diemTot = d + (if che <= 1 then 0.8 else 0.2)
	end
	for _, doc in { 10, 32, 58 } do
		for goc = 0, 330, 30 do
			local x, y = math.rad(goc), math.rad(doc)
			local d = Vector3.new(math.cos(y) * math.sin(x), math.sin(y), math.cos(y) * math.cos(x))
			local dd = cham(d)
			if dd > diemTot then
				tot, diemTot = d, dd
			end
		end
	end
	local _, cheTot = cham(tot)
	local chui = h.Y < a.root.Position.Y - 1.1 and hc.UpVector.Y < -0.5 -- đầu cắm xuống, thân ở trên
	if m._namToan == nil or cheTot >= 3 or chui then
		m._namToan = chui or cheTot >= 3 or hc.LookVector:Dot(tot) < 0
	end
	if m._namToan and not m._namNgang then
		-- hướng nào cũng khuất mặt (ngã chúi đầu): lấy trọn CẢ NGƯỜI từ bên hông, thấp, cho rõ dáng ngã
		local truc = phang(h - a.root.Position)
		local ngang = if truc.Magnitude > 1.2 then Vector3.new(-truc.Z, 0, truc.X).Unit else phang(a.root.CFrame.RightVector)
		if ngang.Magnitude < 0.1 then
			ngang = Vector3.new(0, 0, 1)
		end
		m._namNgang = (ngang.Unit + Vector3.new(0, 0.22, 0)).Unit
	end
	m._namH = tot
	return tot
end
local function dungGoc(m, lech: number, nang: number): CFrame?
	if GOC_MOI[m.loai] then
		return G.dung(m, lech, nang)
	end
	local loai = m.loai
	local troi = troiCua(m)
	local ben = m.ben or 1
	local quay = ben * math.min(troi, 6) * 0.9 + lech -- máy trôi chậm quanh nhân vật cho cảnh "sống"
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
		if m.a and m.a.model.Parent then
			tam = tam:Lerp(m.a.root.Position, 0.7)
		end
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
	local f = huongQuay(m)
	if a.trangThai ~= "nam" then
		(a :: any)._namTu = nil
	end
	len -= Vector3.new(0, cuiDau(m) * 1.5, 0)
	-- 2026-12-22: người đang NẰM (ngã, ngất): góc cận tính theo hướng mặt người đứng nên máy dí sát vào mũ/thân.
	-- Luôn quay từ trên chéo xuống, đủ xa thấy cả người và mặt (trừ toàn cảnh / two-shot / qua vai)
	if a.trangThai == "nam" and not HAI_NGUOI[loai] and loai ~= "quavai" and loai ~= "nhom3" and not QUA_VAI_B[loai] then
		-- 2026-12-25: người nằm phải thấy MẶT và đầu nằm giữa khung (trước đây quay từ trên xuống chỉ thấy lưng).
		-- Ngửa mặt: máy phía chân, chếch cao nhìn vào mặt. Nghiêng / sấp: máy sát đất về phía mặt.
		-- đang ngã / lật người (1,1 giây đầu): MỘT khung rộng đứng yên thấy trọn cú ngã, nằm yên rồi mới vào mặt
		-- (trước đây tìm lại hướng mặt 4 lần mỗi giây -> máy nhảy góc liên tục lúc đang ngã)
		local x = a :: any
		if not x._namTu then
			x._namTu = os.clock()
			local ng = xoayY(f, ben * 35)
			x._namCo = (ng + Vector3.new(0, 0.6, 0)).Unit
		end
		if os.clock() - x._namTu < 1.1 then
			local giua = r + Vector3.new(0, 0.2, 0)
			return CFrame.lookAt(giua + x._namCo * 8.5 + len, giua)
		end
		local hg = namHuong(m)
		if m._namToan then
			local giua = (h + a.root.Position) / 2 + Vector3.new(0, 0.3, 0)
			return CFrame.lookAt(giua + xoayY(m._namNgang, lech) * 7.5 + len, giua)
		end
		hg = xoayY(hg, quay)
		local pos = h + hg * 4.8 + len
		local dat = h.Y - 1.2
		pos = Vector3.new(pos.X, math.max(pos.Y, dat + 0.9), pos.Z)
		return CFrame.lookAt(pos, h)
	end
	-- bong bóng thoại tự bám sát đỉnh đầu theo khoảng cách máy (DaoDien) nên chỉ cần chừa ít:
	-- mặt nằm quanh 1/3 trên khung như kênh gốc, không để trời chiếm nửa hình
	local nhinLen = if m.noi then 0.5 else 0.2
	if loai == "satgan" then
		-- 2026-12-25: người nghe đứng sát trước mặt -> máy chen vào GIỮA hai người (ống rộng), người nghe ở sau máy nên không lọt khung
		local hg = xoayY(f, ben * 6 + quay)
		return CFrame.lookAt(h + hg * 2.4 + Vector3.new(0, -0.3, 0) + len, h + Vector3.new(0, -0.05, 0))
	elseif loai == "sat" then
		local kc = (if m.noi then 4.4 else 3.7) - math.min(troi, 4) * 0.1
		local hg = xoayY(f, ben * 7 + quay)
		return CFrame.lookAt(h + hg * kc + Vector3.new(0, -0.55, 0) + len, h + Vector3.new(0, nhinLen * 0.8, 0))
	elseif loai == "can2" then
		local hg = xoayY(f, ben * 11 + quay)
		return CFrame.lookAt(h + hg * 6 + Vector3.new(0, -1, 0) + len, h + Vector3.new(0, nhinLen - 0.3, 0))
	elseif loai == "thap" then
		local hg = xoayY(f, ben * 11 + quay)
		local pos = phang(r) + hg * 5.6 + Vector3.new(0, r.Y - 1.1, 0) + len
		return CFrame.lookAt(pos, h + Vector3.new(0, nhinLen * 0.6, 0))
	elseif loai == "nghieng" then
		local hg = xoayY(f, ben * 12 + quay)
		return CFrame.lookAt(h + hg * 5.4 + Vector3.new(0, -0.6, 0) + len, h + Vector3.new(0, nhinLen, 0)) * CFrame.Angles(0, 0, math.rad(ben * 15))
	elseif loai == "trung" then
		-- trung cảnh (thấy tới đầu gối): máy ngang ngực, hơi ngước lên như kênh gốc
		local hg = xoayY(f, ben * 13 + quay)
		local pos = phang(r) + hg * 6.3 + Vector3.new(0, r.Y + 0.1, 0) + len
		return CFrame.lookAt(pos, r + Vector3.new(0, 1 + (if m.noi then 0.6 else 0), 0))
	elseif loai == "canguoi" then
		-- CẢ NGƯỜI như kênh Zoomy: thấy từ đầu tới chân, chừa trời phía trên, máy ngang ngực, gần như đứng yên
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		local pos = phang(r) + xoayY(f, ben * 12 + quay * 0.5) * (8 * sc) + Vector3.new(0, dat + 3.3 * sc, 0) + len
		return CFrame.lookAt(pos, Vector3.new(r.X, dat + 3.0 * sc, r.Z))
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
		return CFrame.lookAt(h + xoayY(f, ben * 4 + quay) * (2.2 * s) + Vector3.new(0, 0.12 * s, 0) + len, h + Vector3.new(0, 0.12 * s, 0))
	elseif loai == "satdat" or loai == "satdatrong" or loai == "phanung" or loai == "quavat" then
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		if loai == "satdat" then
			-- sát đất ngước: máy cách 6 stud, cao 0,6 stud trên đất, thấy rõ mặt
			local pos = phang(r) + xoayY(f, ben * 11 + quay) * (6 * sc) + Vector3.new(0, dat + 0.6 * sc, 0) + len
			return CFrame.lookAt(pos, h + Vector3.new(0, 0.1 * sc, 0))
		elseif loai == "satdatrong" then
			local pos = phang(r) + xoayY(f, ben * 25 + quay) * (3.6 * sc) + Vector3.new(0, dat + 0.4 * sc, 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, dat + 4.9 * sc, r.Z))
		elseif loai == "phanung" then
			local pos = phang(r) + xoayY(f, ben * 9 + quay) * (4.6 * sc) + Vector3.new(0, dat + 3.6 * sc, 0) + len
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
		local pos = phang(r) + xoayY(f, ben * 9 + quay) * (4.6 * sc) + Vector3.new(0, dat + P[1] * sc, 0) + len
		local cf = CFrame.lookAt(pos, Vector3.new(r.X, dat + P[2] * sc, r.Z))
		if P[3] ~= 0 then
			cf *= CFrame.Angles(0, 0, math.rad(ben * P[3]))
		end
		return cf
	elseif TAY_LAU[loai] then
		local dat = r.Y - (a.caoGoc or 3)
		local sc = math.clamp((h.Y - dat) / 4.6, 0.6, 3)
		if tayXong(m) then
			-- đã thấy tay: CẮT sang trung cảnh ngang ngực (như trung34) để người xem theo dõi cả hành động
			local pos = phang(r) + xoayY(f, ben * 14 + quay) * (7 * sc) + Vector3.new(0, dat + 3.8 * sc, 0) + len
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
		local goc, kc, cao, nhin = ben * 16 + quay, 6.8, 3.8, 3.9
		if loai == "trungnghieng" then
			goc, cao = ben * 13 + quay, 3.6
		elseif loai == "trungvong" then
			-- trôi vòng: lượn 70° quanh nhân vật trong 2,4 giây, khởi động và dừng êm
			local k = math.clamp(troi / TRUNG_VONG_LAU, 0, 1)
			k = k * k * (3 - 2 * k)
			goc = ben * (-20 + 38 * k) + lech
		elseif loai == "trungday" then
			-- đẩy chậm: từ toàn thân trượt vào khung từ gối lên trong 3 giây
			local k = math.clamp(troi / TRUNG_DAY_LAU, 0, 1)
			k = k * k * (3 - 2 * k)
			goc, kc, cao, nhin = ben * 13 + lech, 9 - 3.2 * k, 3.6, 3.4 + 0.5 * k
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
		local pos = phang(tam) + xoayY(f, ben * 22 + quay) * math.max(9 * sc, xa * 2.1) + Vector3.new(0, dat + 4.2 * sc, 0) + len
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
		local vuong = huongHai(m, f, d.Unit, quay)
		local pos = phang(giua) + vuong * math.max(6.2 * sc, d.Magnitude * 0.95) + Vector3.new(0, dat + 3.6 * sc, 0) + len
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
		local kc = math.max(7.5, d.Magnitude * 1.05 + 2.5) - math.min(troi, 6) * 0.2
		local hg = huongHai(m, f, d.Unit, quay)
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
		-- người đứng trước máy to (Bảo...) thì máy ra xa vai hơn, không chui vào tóc/vai
		local sz = b.model:GetExtentsSize()
		local nuaB = math.clamp(math.max(sz.X, sz.Z) / 2, 1, 4)
		-- máy lùi ra và dạt hẳn sang bên: vai người trước máy chỉ còn một mép nhỏ ở rìa khung,
		-- người được quay đứng rõ, to (ống kính hẹp FOV 38)
		local pos = bh - d * (2.9 + nuaB * 0.5) + phai * benVai * (nuaB + 3.2) + Vector3.new(0, -0.35, 0) + len
		-- ngắm lệch ra xa người trước máy -> vai họ bị đẩy ra rìa khung (~1/5), người được quay gần giữa
		return CFrame.lookAt(pos, h + phai * benVai * 0.95 + Vector3.new(0, nhinLen * 0.5, 0))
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
			local hg = xoayY(f, ben * 7 + lech)
			return CFrame.lookAt(h + hg * kc + Vector3.new(0, -0.3, 0) + len, h + Vector3.new(0, nhinLen * 0.5, 0))
		elseif loai == "laotren" then
			-- lao vào từ trên (2026-12-24 theo ý user): máy lao NGANG ở tầm cổ, hơi nhìn xuống,
			-- dừng ở khung CẢ NGƯỜI (đủ đầu, mũ tới chân), ưu tiên phần trên một chút
			local cao = math.max(a.model:GetExtentsSize().Y, 4)
			local dat = r.Y - (a.caoGoc or 3)
			local kc = (3 - 1.55 * k) * cao
			local hg = xoayY(f, ben * 8 + lech)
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
			local hg = xoayY(f, ben * 9 + lech)
			return CFrame.lookAt(r + hg * kc + Vector3.new(0, 1.15, 0) + len, r + Vector3.new(0, 0.95, 0))
		end
		local cao = math.max(a.model:GetExtentsSize().Y, 4)
		local dat = r.Y - (a.caoGoc or 3)
		local kc = (2.6 - 1.15 * k) * cao
		local hg = xoayY(f, ben * 12 + lech)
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
			local k = smk(troi / CHAY_LAU.keora) * (m.tran or 1)
			local tam = tamCoMat(a)
			local pos = h + xoayY(f, ben * (7 + 10 * k) + lech) * ((3.5 + 18.5 * k) * sc) + Vector3.new(0, (-0.3 + 8 * k) * sc, 0) + len
			return CFrame.lookAt(pos, h:Lerp(tam, k) + Vector3.new(0, 0.2 * sc, 0))
		elseif loai == "liavut" then
			-- lia vụt (2026-12-25): máy đứng TRƯỚC MẶT người nói mới, vụt từ bên cạnh vào đúng mặt trong 0,2 giây
			local k = smk((troi - 0.04) / 0.2)
			m._fov = 60
			local pos = h + xoayY(f, ben * 9 + lech) * (5.6 * sc) + Vector3.new(0, -0.6 * sc, 0) + len
			local cf = CFrame.lookAt(pos, h + Vector3.new(0, 0.1 * sc, 0))
			return CFrame.new(pos) * CFrame.Angles(0, math.rad(24 * ben * (1 - k)), 0) * cf.Rotation
		elseif loai == "dollyzoom" then
			-- chóng mặt (Hitchcock): máy lùi ra, ống kính thu vào bù lại -> mặt giữ cỡ, hậu cảnh phóng to
			local k = smk(troi / CHAY_LAU.dollyzoom)
			local d = 5 + 9 * k
			m._fov = 2 * math.deg(math.atan(math.tan(math.rad(30)) * 5 / d))
			return CFrame.lookAt(h + xoayY(f, ben * 14 + lech) * (d * sc) + Vector3.new(0, -0.3 * sc, 0) + len, h)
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
			local k = smk(troi / 1.0)
			local pos = phang(r) + xoayY(f, ben * 18 + lech) * ((3.4 + 0.3 * k) * sc) + Vector3.new(0, cao(2.4 + 2.3 * k), 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, cao(3.2 + 1.4 * k), r.Z))
		elseif loai == "caulen" then
			-- cẩu máy lên cao: từ thấp ngang gối bay lên cao nhìn xuống nhân vật
			local k = smk(troi / CHAY_LAU.caulen) * (m.tran or 1)
			local pos = r + xoayY(f, ben * 12 + lech) * ((6 + 4 * k) * sc) + Vector3.new(0, (-1.5 + 13.5 * k) * sc, 0) + len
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
			-- 2026-12-25: lượn từ bên này sang bên kia TRƯỚC MẶT (không vòng ra sau gáy nữa)
			local goc = -50 + 100 * smk((troi % 7.2) / 3.6 - (if troi % 7.2 > 3.6 then 2 * ((troi % 7.2) - 3.6) / 3.6 else 0))
			return CFrame.lookAt(r + xoayY(f, ben * goc + lech) * (7 * sc) + Vector3.new(0, 0.6 * sc, 0) + len, h + Vector3.new(0, -0.6 * sc, 0))
		elseif loai == "zoommat" then
			-- zoom phản ứng: máy trước mặt, ống kính phóng vụt vào mặt trong 0,15 giây (M.fov) + rung
			return CFrame.lookAt(h + xoayY(f, ben * 12 + lech) * (5 * sc) + Vector3.new(0, -0.2 * sc, 0) + len, h + Vector3.new(0, 0.1 * sc, 0))
		elseif loai == "liangang" then
			-- lia ngang (2026-12-25): máy trước mặt người được gọi tên, xoay êm từ bên cạnh vào mặt
			local k = smk(troi / 0.9)
			local pos = h + xoayY(f, ben * 11 + lech) * (6 * sc) + Vector3.new(0, -0.7 * sc, 0) + len
			local cf = CFrame.lookAt(pos, h + Vector3.new(0, -0.1 * sc, 0))
			return CFrame.new(pos) * CFrame.Angles(0, math.rad(26 * ben * (1 - k)), 0) * cf.Rotation
		elseif loai == "liadoc" then
			-- lia dọc từ chân lên: máy thấp sát đất trước mặt, đứng yên, ngước dần từ giày lên tới mặt
			local k = smk(troi / 0.9)
			local pos = phang(r) + xoayY(f, ben * 12 + lech) * (6 * sc) + Vector3.new(0, cao(0.7), 0) + len
			return CFrame.lookAt(pos, Vector3.new(r.X, cao(2.6 + 2.0 * k), r.Z))
		elseif loai == "nghiengdan" then
			-- nghiêng dần: khung đang thẳng thì từ từ nghiêng 20 độ trong lúc máy tiến vào (mọi thứ bắt đầu sai)
			local k = smk(troi / CHAY_LAU.nghiengdan)
			local pos = h + xoayY(f, ben * 9 + lech) * ((7.5 - 2 * k) * sc) + Vector3.new(0, -0.5 * sc, 0) + len
			return CFrame.lookAt(pos, h + Vector3.new(0, -0.3 * sc, 0)) * CFrame.Angles(0, 0, math.rad(20 * ben * k))
		elseif loai == "camtay" then
			-- máy cầm tay: khung cận vừa, rung lắc tự nhiên như người cầm máy chạy theo
			local t = os.clock()
			local x = math.sin(t * 1.7) * 0.12 + math.sin(t * 3.1) * 0.05
			local y = math.sin(t * 2.3) * 0.1
			local pos = h + xoayY(f, ben * 11 + quay) * (6 * sc) + Vector3.new(x * sc, (-1 + y) * sc, x * 0.5 * sc) + len
			return CFrame.lookAt(pos, h + Vector3.new(0, 0.2 * sc, 0)) * CFrame.Angles(0, 0, math.rad(math.sin(t * 1.3) * 2))
		end
		-- các cú cũ có trong CHAY_LAU (dayvai, trungday, trungvong, pov, toanbay) đã dựng ở nhánh riêng
		return nil
	elseif loai == "sau" then
		local sau = xoayY(-f, lech)
		return CFrame.lookAt(r + sau * 6 + Vector3.new(0, 1.5, 0) + xoayY(f, 90) * ben * 1.3 + len, r + f * 8 + Vector3.new(0, 1.2, 0))
	elseif loai == "truoc" then
		local pos = r + xoayY(f, ben * 9 + lech) * 6.5
		pos = Vector3.new(pos.X, r.Y - a.caoGoc + 2.4, pos.Z) + len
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

-- ===================================================================================================================
-- 32 GÓC MÁY MỚI (2026-12-25, user duyệt hết sau khi xem mô phỏng 3D "Góc máy còn thiếu so với Zoomy")
-- Mỗi góc: { fov, lau = giây của cú máy, thay = góc dùng thay khi thiếu người / vật hoặc bị chắn,
--   can(m) = có quay được không (tìm người kia, đạo cụ, xếp người phụ), dung(m, t, V) = vị trí máy + điểm ngắm,
--   diem(m) = những điểm phải thấy rõ (mặc định: người m.a) }
-- V.p(x, y, z): toạ độ theo nhân vật: x ngang (đổi bên theo m.ben), y so với mặt đất, z ra phía trước mặt; đơn vị người cỡ thường
do
	local Y = Vector3.yAxis
	local function hd(): any
		return C.hd or {}
	end
	local function matDat(p: Vector3): number
		return if hd().matDat then hd().matDat(p) else p.Y - 3
	end
	local function daoCu(loai: string): any
		local r = hd().daoCu and hd().daoCu[loai]
		return if r and not r.het and r.model.Parent then r else nil
	end
	-- đạo cụ hai người (dây, bàn) có thể chưa dựng xong lúc máy cắt: HanhDong đánh dấu trước
	local function sapCo(a, loai: string): any
		local s = a._sapDC
		return if s and s.loai == loai and os.clock() - s.luc < 6 then s else nil
	end
	local function con(x): boolean
		return x ~= nil and x.model.Parent ~= nil and not x._an
	end
	local function toi(a, b): (Vector3, number)
		local v = phang(b.root.Position - a.root.Position)
		return if v.Magnitude > 0.05 then v.Unit else huongMat(a), v.Magnitude
	end
	local function chanY(a): number
		return a.root.Position.Y - (a.caoGoc or 3) + (a.haXe or 0)
	end
	local function e(x: number): number
		local k = math.clamp(x, 0, 1)
		return k * k * (3 - 2 * k)
	end
	local function heXY(goc: Vector3, F: Vector3, ben: number, sc: number)
		local S = Y:Cross(F) * ben
		return function(x: number, y: number, z: number): Vector3
			return goc + S * (x * sc) + F * (z * sc) + Vector3.new(0, y * sc, 0)
		end
	end
	local function coNguoi(a): number
		return math.clamp((diemDau(a).Y - chanY(a)) / 4.6, 0.6, 3)
	end
	-- hệ toạ độ gắn với nhân vật; dungIm = chốt chỗ đứng lúc mở cú máy (nhảy, bay, rơi thì máy không chạy theo gốc)
	local function he(m, F: Vector3?, dungIm: boolean?)
		local a = m.a
		if dungIm then
			if not m._goc then
				local p = a.root.Position
				m._goc = Vector3.new(p.X, matDat(p), p.Z)
				m._F = F or huongMat(a)
				m._sc = if a.trangThai == "dung" and not a._bay then coNguoi(a) else math.clamp((a.caoGoc or 3) / 3, 0.6, 3)
			end
			return heXY(m._goc, m._F, m.ben, m._sc), m._sc
		end
		local p = a.root.Position
		local sc = if a.trenXe then 1 else coNguoi(a)
		return heXY(Vector3.new(p.X, chanY(a), p.Z), F or huongQuay(m), m.ben, sc), sc
	end

	------------------------------------------------ xếp người phụ cho đúng bố cục (chỉ ngay lúc cắt cảnh, sang cú khác trả về chỗ cũ)
	local daXep: { [any]: { cu: CFrame, moi: Vector3 } } = {}
	function G.traXep()
		for x, v in daXep do
			if x.model.Parent and ranhNguoi(x) and (x.root.Position - v.moi).Magnitude < 0.6 then
				x.root.CFrame = v.cu
			end
		end
		for x in daXep do
			x._xepMay = nil
		end
		table.clear(daXep)
	end
	local opXep = OverlapParams.new()
	opXep.FilterType = Enum.RaycastFilterType.Exclude
	opXep.RespectCanCollide = true
	local tiaXep = RaycastParams.new()
	tiaXep.FilterType = Enum.RaycastFilterType.Exclude
	tiaXep.RespectCanCollide = true
	local function xep(x, p: Vector3, nhin: Vector3, tu: Vector3, bo: { any }): boolean
		if M.chiDanCanh or not ranhNguoi(x) or x.trenXe or x._dcTam or x._coDang or x._haThap then
			return false
		end
		local y = matDat(Vector3.new(p.X, tu.Y + 1, p.Z))
		if math.abs(y - (tu.Y - 3)) > 2.4 and math.abs(y - matDat(tu)) > 1.3 then
			return false
		end
		local q = Vector3.new(p.X, y, p.Z)
		for _, b in coMat() do
			if b ~= x and not table.find(bo, b) and phang(b.root.Position - q).Magnitude < 2.6 then
				return false
			end
		end
		local bao = {}
		for _, b in C.danhSach do
			table.insert(bao, b.model)
		end
		opXep.FilterDescendantsInstances = bao
		tiaXep.FilterDescendantsInstances = bao
		if #workspace:GetPartBoundsInBox(CFrame.new(q + Vector3.new(0, 3, 0)), Vector3.new(2.4, 3.8, 2.4), opXep) > 0 then
			return false
		end
		local t0 = Vector3.new(tu.X, y + 2.5, tu.Z)
		if workspace:Raycast(t0, q + Vector3.new(0, 2.5, 0) - t0, tiaXep) then
			return false
		end
		if not daXep[x] then
			daXep[x] = { cu = x.root.CFrame, moi = Vector3.zero }
		end
		local r = Vector3.new(q.X, y + x.caoGoc, q.Z)
		local d = phang(nhin - r)
		x.root.CFrame = CFrame.lookAt(r, r + (if d.Magnitude > 0.05 then d else Vector3.zAxis))
		daXep[x].moi = r
		x._xepMay = true -- bước chống chồng người đừng dời đi giữa cú máy
		return true
	end
	-- người đang rảnh, gần nhất trước
	local function ranhGan(a, xa: number, bo: any?): { any }
		local ds = {}
		for _, x in coMat() do
			if x ~= a and x ~= bo and ranhNguoi(x) and not x.trenXe and toi(a, x) and (x.root.Position - a.root.Position).Magnitude < xa then
				table.insert(ds, x)
			end
		end
		table.sort(ds, function(p, q)
			return (p.root.Position - a.root.Position).Magnitude < (q.root.Position - a.root.Position).Magnitude
		end)
		return ds
	end
	local function haiNguoi(m, gan: number, xa: number): boolean
		local a = m.a
		if (not con(m.b) or m.b == a) and con(m.nghe) and m.nghe ~= a then
			local _, d = toi(a, m.nghe)
			if d > gan and d < xa then
				m.b = m.nghe -- người đang đối đáp với a
			end
		end
		if not con(m.b) or m.b == a then
			m.b = nil
			local tot = xa
			for _, x in coMat() do
				if x ~= a then
					local _, d = toi(a, x)
					if d > gan and d < tot then
						m.b, tot = x, d
					end
				end
			end
		end
		if not m.b then
			return false
		end
		local _, d = toi(a, m.b)
		return d > gan and d < xa
	end
	-- kẻ khổng lồ: đạo cụ quái, hoặc nhân vật to gấp 1,7 lần
	local function khongLo(m): any
		local r = daoCu("quai")
		if r and phang(r.nen.Position - m.a.root.Position).Magnitude < 45 then
			return { p = r.nen.Position, cao = r.cao, model = r.model, r = r }
		end
		for _, x in coMat() do
			if x ~= m.a and coNguoi(x) > coNguoi(m.a) * 1.7 and (x.root.Position - m.a.root.Position).Magnitude < 40 then
				return { p = Vector3.new(x.root.Position.X, chanY(x), x.root.Position.Z), cao = coNguoi(x) * 5.4, model = x.model, nguoi = x }
			end
		end
		return nil
	end
	local function diemQuai(m): { Vector3 }
		local q = khongLo(m)
		if not q then
			return {}
		end
		return { q.p + Vector3.new(0, q.cao * 0.88, 0), q.p + Vector3.new(0, q.cao * 0.7, 0), q.p + Vector3.new(0, q.cao * 0.5, 0) }
	end
	local function phiaQuai(m): (Vector3, number, any)
		local q = khongLo(m)
		if not q then
			return huongMat(m.a), 14, nil
		end
		local v = phang(q.p - m.a.root.Position)
		return if v.Magnitude > 0.5 then v.Unit else huongMat(m.a), v.Magnitude, q
	end
	local function giu(m, ...)
		m.giuDs = { ... }
	end

	------------------------------------------------ GÓC ZOOMY CÓ MÀ TOOL TRƯỚC ĐÂY THIẾU
	-- ZM1 qua vai, người kia ở xa: vai người nghe nhỏ ở mép, người nói cả người ở giữa
	GOC_MOI.quavaixa = { fov = 44, lau = 2.2, thay = "trung34", can = function(m)
		if not haiNguoi(m, 6, 34) then
			return false
		end
		local d = toi(m.a, m.b)
		if d:Dot(huongMat(m.a)) < 0.4 and not ranhNguoi(m.a) then
			return false
		end
		quayVao(m.a, m.b)
		giu(m, m.b)
		return true
	end, dung = function(m, t)
		local a, b = m.a, m.b
		local D, L = toi(a, b)
		local _, sc = he(m)
		local lui = 8 + L * 0.12 -- lùi xa vai để vai chỉ là mảng nhỏ ở mép khung
		local kc = L + lui
		local fov = math.clamp(math.deg(2 * math.atan(5.9 * sc / kc)), 31, 50)
		local s = 0.94 * math.tan(math.rad(fov / 2)) * 16 / 9 * (lui + 0.3) * (L + lui) / L
		local p = heXY(Vector3.new(a.root.Position.X, chanY(a), a.root.Position.Z), D, m.ben, 1)
		return p(s, 4.5 * sc, L + lui - 0.4 * e(t / 3)), p(0, 3.2 * sc, 0), fov
	end }
	-- ZM2 hai lớp: người nói ở trước, người phản ứng thấy rõ mặt phía sau
	GOC_MOI.hailop = { fov = 52, lau = 2.2, thay = "can2", can = function(m)
		local a = m.a
		local r, f, sc = a.root.Position, huongMat(a), coNguoi(a)
		local S = Y:Cross(f)
		for _, x in ranhGan(a, 30) do
			for _, b in { m.ben, -m.ben } do
				if xep(x, r + S * (4.7 * b * sc) - f * (3.2 * sc), r + f * 9 + S * (1.5 * b), r, {}) then
					m.b, m.ben, m.chotBen = x, b, true
					giu(m, x)
					return true
				end
			end
		end
		return false
	end, dung = function(m, t)
		local p = he(m, huongMat(m.a))
		return p(-1.3, 3.7, 7 - 0.4 * e(t / 4)), p(0.5, 3.8, 0)
	end }
	-- ZM3 quái khổng lồ choán nền sau lưng
	GOC_MOI.quaisau = { fov = 66, lau = 2.4, thay = "thap", can = function(m)
		local d, _, q = phiaQuai(m)
		return q ~= nil and d:Dot(huongMat(m.a)) < -0.45
	end, dung = function(m, t)
		local d = phiaQuai(m)
		local p = he(m, -d)
		return p(1.6, 1.6, 7.4 - 0.5 * e(t / 4)), p(0, 5.1, 0)
	end, coQuai = true }
	-- ZM4 nhỏ bé trước kẻ khổng lồ: trọng tâm là con quái
	GOC_MOI.nhobe = { fov = 62, lau = 2.4, thay = "thap", rong = true, khuatMat = true, can = function(m)
		local d, _, q = phiaQuai(m)
		if q and d:Dot(huongMat(m.a)) < 0.3 then
			if not ranhNguoi(m.a) then
				return false
			end
			task.spawn(pcall, C.quayVe, m.a, q.p, 0.15)
		end
		return q ~= nil
	end, dung = function(m, t)
		local d, L, q = phiaQuai(m)
		local p, sc = he(m, d)
		local cao = if q then q.cao else 14
		local tam = p(0.8, 0, 0) + d * (L - 1) + Vector3.new(0, cao * 0.6, 0)
		return p(4.2, 1.8, -10 + 0.5 * e(t / 4)), tam, math.clamp(math.deg(2 * math.atan(cao * 0.66 / (L + 10 * sc))) * 1.2, 46, 72)
	end, diem = diemQuai, coQuai = true }
	-- ZM5 vật khổng lồ choán một bên khung
	GOC_MOI.vatto = { fov = 58, lau = 2.2, thay = "canguoi", dc = "vatto", can = function(m)
		local r = daoCu("vatto")
		if not r or phang(r.goc.Position - m.a.root.Position).Magnitude > 14 then
			return false
		end
		m.ben = if (r.goc.Position - m.a.root.Position):Dot(Y:Cross(huongMat(m.a))) > 0 then -1 else 1
		m.chotBen = true
		return true
	end, dung = function(m, t)
		local p = he(m, huongMat(m.a))
		return p(1.4, 2.7, 11.6 - 0.5 * e(t / 4)), p(-1.1, 3.9, 0)
	end }
	-- ZM6 đội vật nặng, nhìn từ dưới
	GOC_MOI.doinang = { fov = 70, lau = 2.4, thay = "thap", dc = "hop", can = function(m)
		local r = daoCu("hop")
		return r ~= nil and r.chu == m.a
	end, dung = function(m, t)
		local p = he(m, huongMat(m.a))
		return p(1.5, 1.5, 7.2), p(0, 5.1, 0), nil, math.sin(t * 3) * 1.5
	end }
	-- ZM7 vươn tay vào ống kính rất rộng
	GOC_MOI.vuontay = { fov = 84, lau = 1.6, thay = "sat", can = function()
		return true
	end, dung = function(m, t)
		local p = he(m, huongMat(m.a))
		return p(-0.5, 4.5, 4.6 - 0.25 * e(t / 2)), p(-0.1, 4.3, 0.5), nil, 4 * m.ben
	end }
	-- ZM8 hàng người chéo sâu
	GOC_MOI.hangnguoi = { fov = 56, lau = 2.2, thay = "canguoi", can = function(m)
		local a = m.a
		local r, f, sc = a.root.Position, huongMat(a), coNguoi(a)
		local S = Y:Cross(f)
		for _, b in { m.ben, -m.ben } do
			local ds: { any } = {}
			for _, x in ranhGan(a, 45) do
				local i = #ds + 1
				if i > 4 then
					break
				end
				local q = r - S * (3.5 * i * b * sc) - f * (0.8 * i * sc)
				if xep(x, q, q + f * 5, r, {}) then
					table.insert(ds, x)
				end
			end
			if #ds >= 2 then
				m.ben, m.chotBen, m.giuDs = b, true, ds
				return true
			end
			G.traXep()
		end
		return false
	end, dung = function(m, t)
		local p = he(m, huongMat(m.a))
		return p(2.7, 3.1, 6.4 - 0.3 * e(t / 4)), p(-0.5, 3.9, 0)
	end }
	-- ZM9 cả đội quay lưng nhìn quản trò, chừa khoảng trống ở giữa
	GOC_MOI.doinhin = { fov = 48, lau = 2.4, thay = "canguoi", can = function(m)
		local a = m.a
		local r, f, sc = a.root.Position, huongMat(a), coNguoi(a)
		local S = Y:Cross(f)
		local ds = {}
		local cho = { { 3.3, 9 }, { -3.3, 9 }, { 6.5, 8.4 }, { -6.5, 8.4 } }
		for _, x in ranhGan(a, 45) do
			for i, c in cho do
				if xep(x, r + S * (c[1] * sc) + f * (c[2] * sc), r, r, {}) then
					table.insert(ds, x)
					table.remove(cho, i)
					break
				end
			end
		end
		m.giuDs = ds
		return #ds >= 2
	end, dung = function(m, t)
		local p = he(m, huongMat(m.a))
		return p(0, 5.2, 19.5 - 1.2 * e(t / 4)), p(0, 3.1, 0)
	end }
	-- ZM10 đối đầu qua mặt bàn
	GOC_MOI.matban = { fov = 50, lau = 2.6, thay = "can2", dc = "ban", can = function(m)
		local r = daoCu("ban")
		local s = sapCo(m.a, "ban")
		m.b = if r and r.chu == m.a then r.nguoi2 elseif r and r.nguoi2 == m.a then r.chu elseif s then s.ban else nil
		giu(m, m.b)
		return con(m.b)
	end, dung = function(m, t)
		local D, L = toi(m.a, m.b)
		local p, sc = he(m, D)
		return p(5 + math.sin(t * 15) * 0.02, 5.3, math.min(L / sc, 7) + 1.6), p(0.3, 3.7, 0) -- phía tay chống bàn của người kia: tay vật không che mặt
	end }
	-- ZM11 dọc theo sợi dây
	GOC_MOI.docday = { fov = 56, lau = 2.6, thay = "thap", dc = "day", can = function(m)
		local r = daoCu("day")
		local s = sapCo(m.a, "day")
		m.b = if r and r.chu == m.a then r.nguoi2 elseif r and r.nguoi2 == m.a then r.chu elseif s then s.ban else nil
		return con(m.b)
	end, dung = function(m, t)
		local p = he(m, (toi(m.a, m.b)))
		return p(-1.3, 3.7, 6.4 - 0.3 * e(t / 3)), p(0, 3.7, -0.3)
	end }
	-- ZM12 cưỡi thú (hoặc lái xe), nhìn từ trước
	GOC_MOI.cuoithu = { fov = 60, lau = 2.2, thay = "truoc", can = function(m)
		return m.a.trenXe == true or sapCo(m.a, "thu") ~= nil
	end, dung = function(m, _t)
		local a = m.a
		local r = a.root.Position
		local dat = if a.trenXe then chanY(a) else matDat(r)
		local hY = math.max(diemDau(a).Y - dat, 4.6)
		local p = heXY(Vector3.new(r.X, dat, r.Z), huongMat(a), m.ben, 1)
		if m.canThu then
			return p(4.2, hY + 0.3, 8.6), p(0, hY - 0.9, 0), 40 -- gần mặt người cưỡi, lệch một bên đầu thú
		end
		return p(1.7, hY * 0.6, 9.4), p(0, hY - 1.6, 0)
	end }
	-- ZM13 cưỡi thú, qua vai nhìn đối thủ
	GOC_MOI.quavaithu = { fov = 46, lau = 2.2, thay = "cuoithu", can = function(m)
		if not (m.a.trenXe and haiNguoi(m, 3.6, 30) and m.b.trenXe) then
			return false
		end
		giu(m, m.b)
		return true
	end, dung = function(m, _t)
		local a, b = m.a, m.b
		local D, L = toi(a, b)
		local p = heXY(Vector3.new(a.root.Position.X, chanY(a), a.root.Position.Z), D, m.ben, 1)
		return p(5, diemDau(b).Y - chanY(a) + 0.6, L + 5.6), p(0, diemDau(a).Y - chanY(a) - 1.8, 0)
	end }
	-- ZM14 chạy về phía máy, quái đuổi phía sau
	GOC_MOI.quaiduoi = { fov = 68, lau = 2.6, thay = "truoc", can = function(m)
		local d, _, q = phiaQuai(m)
		return q ~= nil and (d:Dot(huongMat(m.a)) < 0 or os.clock() - (if q.r then q.r.luc or 0 else 0) < 1)
	end, dung = function(m, t)
		local a = m.a
		-- lúc mới bỏ chạy còn đang xoay người: theo hướng ngược phía quái
		local d, _, q = phiaQuai(m)
		local f = huongMat(a)
		if q and f:Dot(-d) < 0.5 and (a._dangDi or t < 0.8) then
			f = -d
		end
		m._fChay = if m._fChay then (m._fChay:Lerp(f, 0.12)) else f
		local F = if m._fChay.Magnitude > 0.05 then m._fChay.Unit else f
		local p = he(m, F)
		return p(1.3 + math.sin(t * 13) * 0.05, 1.9 + math.sin(t * 17) * 0.05, 7.2), p(0, 4.7, 0)
	end, coQuai = true }
	-- ZM15 leo vách, nhìn từ dưới lên đỉnh
	GOC_MOI.leolen = { fov = 66, lau = 2.2, thay = "canguoi", khuatMat = true, can = function(m)
		return m.a.trangThai == "leo"
	end, dung = function(m, _t)
		local p = he(m, -huongMat(m.a))
		return p(0.9, -1.5, 6.2), p(0, 5.1, 0)
	end }
	-- ZM16 leo vách, thấy mặt và vực bên dưới (đầu ngửa lên nhìn đỉnh)
	GOC_MOI.leoxuong = { fov = 66, sau = 60, lau = 2.2, thay = "leolen", can = function(m)
		return m.a.trangThai == "leo" and m.a.root.Position.Y - matDat(m.a.root.Position - huongMat(m.a) * 3) > 7
	end, dung = function(m, _t)
		local p = he(m, -huongMat(m.a))
		m._len = -huongMat(m.a) -- phía ngoài vách là phía trên khung: mặt người leo đứng thẳng, không bị lộn ngược
		return p(0.5, 9.6, 0.7), p(0, 4.4, 0.5)
	end, nguaDau = 52 }
	-- ZM17 từ đỉnh cao nhìn xuống
	GOC_MOI.dinhcao = { fov = 50, sau = 60, lau = 2.2, thay = "canguoi", khuatMat = true, can = function(m)
		local a, tot = m.a, nil
		for _, x in coMat() do
			local _, d = toi(a, x)
			if x ~= a and x.root.Position.Y - a.root.Position.Y > 8 and d < 45 and x.trangThai ~= "leo" and (tot == nil or x == m.b) then
				tot = x
			end
		end
		m.b = tot
		giu(m, tot)
		return tot ~= nil
	end, dung = function(m, t)
		local a, b = m.a, m.b
		local D, L = toi(a, b)
		local p = heXY(Vector3.new(a.root.Position.X, chanY(a), a.root.Position.Z), D, m.ben, 1)
		return p(5.4, chanY(b) - chanY(a) + 6.8 - 0.4 * e(t / 4), L + 3.6), p(0, 3.4, 0),
			math.clamp(math.deg(2 * math.atan(5 / (0.6 * Vector3.new(L + 3.6, chanY(b) - chanY(a) + 4, 0).Magnitude))), 9, 50) -- vách cao: zoom lại cho còn thấy rõ người
	end }
	-- ZM18 bật nhảy, nhìn từ dưới
	GOC_MOI.batnhay = { fov = 64, lau = 1.6, thay = "thap", can = function(m)
		return m.a.trangThai == "dung"
	end, dung = function(m, _t)
		local p, sc = he(m, nil, true)
		local len = math.max(0, (diemDau(m.a).Y - m._goc.Y) / sc - 4.6)
		return p(1.2, 0.9, 7.6), p(0, 3.6 + len * 0.9, 0)
	end }
	-- ZM19 bị đánh bay lên trời: máy đứng yên ngước theo
	GOC_MOI.baymat = { fov = 58, lau = 2.6, thay = "canguoi", rong = true, khuatMat = true, tuDo = true, can = function(m)
		return m.a._bay == nil or os.clock() - m.a._bay.luc < 1
	end, dung = function(m, _t)
		local a = m.a
		local p = he(m, nil, true)
		if a._bay and not a._an then
			m._theo = a.root.Position + Vector3.new(0, 0.6, 0)
		end
		local nhin = m._theo or p(0, 3.4, 0)
		return p(-1.2, 2.4, 9), nhin, 58 - 16 * math.clamp((nhin.Y - m._goc.Y - 4) / 16, 0, 1)
	end }
	-- ZM20 nhìn chếch xuống người nằm bẹp (ngửa mặt)
	GOC_MOI.namchech = { fov = 46, lau = 2, thay = "canguoi", can = function(m)
		return m.a.trangThai == "nam" and m.a.head.CFrame.LookVector.Y > 0.3 and m.a.root.AssemblyLinearVelocity.Magnitude < 3
	end, dung = function(m, t)
		local a = m.a
		local h, r = a.head.Position, a.root.Position
		local d = phang(r - h)
		d = if d.Magnitude > 0.2 then d.Unit else huongMat(a)
		local sc = math.clamp((a.caoGoc or 3) / 3, 0.6, 3)
		local giua = h:Lerp(r, 0.75)
		return giua + d * (4.4 * sc) + Y * ((9.6 - 0.7 * e(t / 3.4)) * sc) + Y:Cross(d) * (0.6 * m.ben), giua
	end }
	-- ZM21 người ngã ở tiền cảnh, kẻ thắng đứng sau
	GOC_MOI.kethang = { fov = 50, lau = 2.4, thay = "thap", can = function(m)
		local a = m.a
		if a.trangThai ~= "dung" then
			return false
		end
		if a._dcTam and hd().catDaoCu then
			hd().catDaoCu(a) -- vừa kéo co / vật tay xong: buông dây, rời bàn
			a._coDang = false
		end
		local b, gan = nil, 60
		for _, x in coMat() do
			local _, d = toi(a, x)
			if x ~= a and x.trangThai == "nam" and d < gan then
				b, gan = x, d
			end
		end
		if not b then
			return false
		end
		m.b = b
		giu(m, b)
		if gan < 3.6 or gan > 8 then
			-- kẻ thắng đứng lại cách người ngã 5 stud
			local d = toi(b, a)
			local pb = b.root.Position
			for _, g in { 0, 45, -45, 90, -90, 180 } do
				local q = pb + xoayY(d, g) * 5
				if xep(a, q, pb, Vector3.new(pb.X, matDat(pb) + 3, pb.Z), { b }) then
					return true
				end
			end
			return false
		end
		if ranhNguoi(a) and toi(a, b):Dot(huongMat(a)) < 0.85 then
			task.spawn(pcall, C.quayVe, a, b.root.Position, 0.15)
		end
		return true
	end, dung = function(m, t)
		local D, L = toi(m.a, m.b)
		local p, sc = he(m, D)
		return p(1.4, 2.6, L / sc + 5.4 - 0.5 * e(t / 4)), p(0, 3.3, 0)
	end }
	-- ZM22 đi xuyên qua cổng
	GOC_MOI.xuyencong = { fov = 54, lau = 3, thay = "trungday", dc = "cong", can = function(m)
		local r = daoCu("cong")
		return r ~= nil and phang(r.goc.Position - m.a.root.Position).Magnitude < 16
	end, dung = function(m, t)
		local r = daoCu("cong")
		local d = if r then phang(r.goc.Position - m.a.root.Position) else huongMat(m.a) * 9
		local p, sc = he(m, d.Unit)
		local L = d.Magnitude / sc
		return p(0, 3.4, L + 11 - (L + 4) * e(t / 3)), p(0, 3.7, 0)
	end, lui = 20 }
	-- ZM23 qua vai nhìn bảng: trọng tâm là tấm bảng
	GOC_MOI.nhinbang = { fov = 48, lau = 2.4, thay = "canguoi", dc = "bang", khuatMat = true, can = function(m)
		local r = daoCu("bang")
		return r ~= nil and phang(r.goc.Position - m.a.root.Position).Magnitude < 12
	end, dung = function(m, t)
		local r = daoCu("bang")
		if not r then
			return nil
		end
		local F = -r.goc.LookVector -- mặt chữ
		local b = if (m.a.root.Position - r.goc.Position):Dot(Y:Cross(F)) > 0 then 1 else -1
		local p = heXY(r.goc.Position, F, b, 1)
		return p(-0.6, 4.4, 11.2 - 0.5 * e(t / 4)), p(1.1, 3.9, 0)
	end, diem = function(_m)
		local r = daoCu("bang")
		return if r then { (r.goc * CFrame.new(0, 4.3, 0.5)).Position, (r.goc * CFrame.new(-2, 4.3, 0.5)).Position, (r.goc * CFrame.new(2, 4.3, 0.5)).Position } else {}
	end }

	------------------------------------------------ GÓC ĐẸP HƠN ZOOMY
	-- HZ1 bám theo vật bay: từ tay người ném tới trước mặt người nhận (m.a = người nhận, m.b = người ném)
	GOC_MOI.bamvat = { fov = 66, lau = 2.2, thay = "can2", vat = true, can = function(m)
		if not haiNguoi(m, 8, 160) then
			return false
		end
		if m.b._vatBay and not m.b._vatBay.Parent then
			m.b._vatBay = nil
		end
		m._vatCu = m.b._vatBay
		giu(m, m.b)
		return true
	end, dung = function(m, t)
		local a, b = m.a, m.b
		local D, L = toi(a, b)
		local p, sc = he(m, D)
		local k = m._k or 0
		local v = b._vatBay
		if m._gia then
			k = m._gia / 2.2
		elseif v and v ~= m._vatCu and v.Parent then
			local q = (v :: Model):GetPivot().Position
			if k < 1 then
				k = math.max(k, math.clamp(1 - phang(q - a.root.Position):Dot(D) / math.max(L - 1.5, 1), 0, 1))
			end
		elseif t > 1.6 then
			k = 1
		end
		m._k = k
		local ks = e(k)
		local z = (L / sc + 3.5) * (1 - ks) + 5.9 * ks
		return p(-3.4 * (1 - ks) - 0.8 * ks, 5.4 - 0.9 * ks + math.sin(ks * math.pi) * 2, z), p(0, 4.4 - 0.2 * ks, 0), 66 - 14 * ks
	end }
	-- HZ2 đóng băng giữa không trung, máy lượn trước mặt
	GOC_MOI.dongbang = { fov = 56, lau = 3.2, thay = "thap", can = function(m)
		return m.a.trangThai == "dung"
	end, dung = function(m, t)
		local p, sc = he(m, nil, true)
		local len = math.max(0, (m.a.root.Position.Y - m._goc.Y) / sc - 3)
		local g = math.rad(-42 + 84 * e((t - 0.5) / 2.4))
		return p(math.sin(g) * 7.8, 2 + len * 0.6, math.cos(g) * 7.8), p(0, 3.4 + len, 0)
	end }
	-- HZ3 trồi lên sau lưng, lộ ra quái
	GOC_MOI.loquai = { fov = 60, lau = 3, thay = "thap", rong = true, khuatMat = true, coQuai = true, can = function(m)
		local d, _, q = phiaQuai(m)
		if q and d:Dot(huongMat(m.a)) < 0.5 then
			if not ranhNguoi(m.a) then
				return false
			end
			task.spawn(pcall, C.quayVe, m.a, q.p, 0.12)
		end
		return q ~= nil
	end, dung = function(m, t)
		local d, L, q = phiaQuai(m)
		local p = he(m, d)
		local k = e((t - 0.3) / 2.4)
		local cao = if q then q.cao else 14
		return p(0, 2.8 + 6.4 * k, -4.4 - 3 * k), p(0, 3.2, 4):Lerp(p(0, 0, 0) + d * L + Vector3.new(0, cao * 0.56, 0), k)
	end, diem = function(m)
		return if troiCua(m) > 2 then diemQuai(m) else {}
	end }
	-- HZ4 lướt sát cỏ rồi ngước lên mặt
	local tiaLuot = RaycastParams.new()
	tiaLuot.FilterType = Enum.RaycastFilterType.Exclude
	GOC_MOI.luotco = { fov = 72, lau = 2.6, thay = "liadoc", can = function(m)
		local a = m.a
		if a.trangThai ~= "dung" or a.trenXe then
			return false
		end
		local ds = {}
		for _, x in C.danhSach do
			table.insert(ds, x.model)
		end
		tiaLuot.FilterDescendantsInstances = ds
		local g = Vector3.new(a.root.Position.X, chanY(a) + 1.6, a.root.Position.Z)
		local kq = workspace:Raycast(g, huongMat(a) * 25, tiaLuot)
		m._xa = (if kq then kq.Distance - 1.5 else 24) / coNguoi(a)
		return m._xa > 11
	end, dung = function(m, t)
		local p, sc = he(m, huongMat(m.a))
		local k, q = e(t / 1.6), e((t - 1.2) / 1)
		local xa = math.min(m._xa or 20, 24)
		local vt = p(1.4 * k, 0, xa - (xa - 5.4) * k)
		-- bám mặt đất: chỗ gồ thì nâng theo
		local san = matDat(Vector3.new(vt.X, chanY(m.a) + 2, vt.Z))
		if math.abs(san - chanY(m.a)) > 2.5 then
			san = chanY(m.a)
		end
		return Vector3.new(vt.X, san + (0.7 + 1.2 * q) * sc, vt.Z), p(0, 0.9 + 3.5 * q, 0), 72 - 16 * q
	end }
	-- HZ5 máy gắn trên người
	GOC_MOI.gannguoi = { fov = 70, lau = 2, thay = "camtay", can = function(m)
		return m.a.trangThai == "dung"
	end, dung = function(m, t)
		local a = m.a
		local sc = if a.trenXe then 1 else coNguoi(a)
		local cf = a.root.CFrame
		local goc = cf * CFrame.new(0, -(a.caoGoc or 3), 0)
		local lac = if a._dangDi then 6 else 2.5
		return (goc * CFrame.new(0.5 * m.ben * sc, 4.1 * sc, -4 * sc)).Position, (goc * CFrame.new(0, 4.5 * sc, 0)).Position, nil, math.sin(t * 3.2) * lac
	end }
	-- HZ6 vòng cung đổi người nói (m.b = người vừa nói, m.a = người sắp nói)
	GOC_MOI.vongcung = { fov = 50, lau = 1.5, thay = "can2", quet = true, can = function(m)
		if not haiNguoi(m, 4.4, 15) then
			return false
		end
		giu(m, m.b)
		quayVao(m.a, m.b)
		return true
	end, dung = function(m, t)
		local a, b = m.a, m.b
		local D, L = toi(b, a) -- từ người cũ sang người mới
		local sc = (coNguoi(a) + coNguoi(b)) / 2
		local u = math.clamp(L / 9, 0.95, 1.5)
		local g = math.pi * e((t - 0.25) / 1.1)
		local giua = (a.root.Position + b.root.Position) / 2
		local y = (chanY(a) + chanY(b)) / 2
		local S = Y:Cross(D) * m.ben
		local pos = Vector3.new(giua.X, y + 4.2 * sc, giua.Z) + S * ((3.6 + 1.8 * math.sin(g)) * u) + D * (1.6 * math.cos(g) * u)
		local d1, d2 = diemDau(b), diemDau(a)
		return pos, d1:Lerp(d2, (1 - math.cos(g)) / 2) - Vector3.new(0, 0.3, 0)
	end }
	-- HZ7 bóng đen trùm lên: máy lùi, trời tối dần, quái nhô lên phía sau
	GOC_MOI.bongden = { fov = 58, lau = 3, thay = "thap", coQuai = true, toi = true, can = function(m)
		local d, _, q = phiaQuai(m)
		return q ~= nil and d:Dot(huongMat(m.a)) < -0.3
	end, dung = function(m, t)
		local d = phiaQuai(m)
		local p = he(m, -d)
		local k = e((t - 0.7) / 1.9)
		G.bong(k)
		return p(1.2, 3.9 - 1.9 * k, 5.6 + 4 * k), p(0, 4.2 + 1.5 * k, 0)
	end }
	-- HZ8 rơi cùng nhân vật
	GOC_MOI.roicung = { fov = 66, sau = 60, lau = 1.6, thay = "canguoi", can = function(m)
		local a = m.a
		return a.trangThai == "leo" or a.trangThai == "tren"
	end, dung = function(m, t)
		local a = m.a
		if not m._ra then
			m._ra = if a.trangThai == "leo" then -huongMat(a) else huongMat(a)
		end
		-- ngã ngửa: mặt ngước lên trời, máy ở trên chếch ra ngoài
		local h = a.head.Position
		local ra = if a.trangThai == "nam" and not a._dangLam then 1 else 1.6
		return h + Vector3.new(0, 5.4, 0) + m._ra * ra + Y:Cross(m._ra) * (0.5 * m.ben), h - Vector3.new(0, 0.3, 0), nil, math.sin(t * 2) * 6
	end }
	-- HZ9 đi giữa hai hàng khán giả
	GOC_MOI.haihang = { fov = 58, lau = 3.2, thay = "trungday", dc = "khan", can = function(m)
		local r = daoCu("khan")
		return r ~= nil and r.chu == m.a and #r.nguoi >= 4
	end, dung = function(m, t)
		local r = daoCu("khan")
		local p, sc = he(m, huongMat(m.a), true)
		local xa = (if r then math.max(r.dai, 12) else 20) / sc + 2
		return p(0, 3.6, xa - (xa - 7) * e(t / 3)), p(0, 3.9, 0)
	end }

	------------------------------------------------ BỘ MÁY CHUNG
	-- bóng tối của góc "bóng đen": lớp màu riêng, sang cú máy khác tắt ngay
	local GOC_THU = { cuoithu = true, quavaithu = true, toan = true, toanthap = true, dacta = true, gocrieng = true, ["goc rieng"] = true }
	local lopToi: ColorCorrectionEffect? = nil
	function G.bong(k: number)
		if M.chiDanCanh and k > 0 then
			return
		end
		if not lopToi then
			if k <= 0 then
				return
			end
			local c = Instance.new("ColorCorrectionEffect")
			c.Name = "BongToi"
			c.Parent = Lighting
			lopToi = c
		end
		local c = lopToi :: ColorCorrectionEffect
		c.Brightness = -0.2 * k
		c.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(165, 150, 215), k)
	end
	-- ngửa đầu người đang leo để thấy mặt; hết cú máy trả lại
	local dangNgua: any = nil
	local function nguaDau(a, do0: number?)
		if dangNgua and (dangNgua.a ~= a or not do0) then
			local o = dangNgua
			dangNgua = nil
			pcall(function()
				o.o[o.p] = o.goc
			end)
		end
		if a and do0 and not dangNgua and not M.chiDanCanh then
			for _, j in a.model:GetDescendants() do
				if j.Name == "Neck" and (j:IsA("AnimationConstraint") or j:IsA("Motor6D")) then
					local o: any = if j:IsA("Motor6D") then j else (j :: AnimationConstraint).Attachment0
					local p = if j:IsA("Motor6D") then "C0" else "CFrame"
					if o then
						local g: CFrame = o[p]
						dangNgua = { a = a, o = o, p = p, goc = g }
						o[p] = CFrame.new(g.Position) * CFrame.Angles(math.rad(do0), 0, 0) * g.Rotation
					end
					break
				end
			end
		end
	end
	function G.dung(m, lech: number, nang: number): CFrame?
		local g = GOC_MOI[m.loai]
		m.ben = m.ben or 1
		if not m.a or not m.a.model.Parent then
			return nil
		end
		local t = m._gia or troiCua(m)
		local pos, nhin, fov, lan = g.dung(m, t)
		if not pos or not nhin then
			return nil
		end
		m._fov = fov or g.fov
		local len = m._len
		m._len = nil
		if lech ~= 0 or nang ~= 0 then
			pos = nhin + xoayY(pos - nhin, lech) + Vector3.new(0, nang, 0)
		end
		if (pos - nhin).Magnitude < 0.1 then
			return nil
		end
		-- máy không chui xuống đất
		local san = matDat(Vector3.new(pos.X, math.max(pos.Y, chanY(m.a)) + 1, pos.Z))
		if pos.Y < san + 0.45 and san - pos.Y < 4 then
			pos = Vector3.new(pos.X, san + 0.45, pos.Z)
		end
		local cf = if len then CFrame.lookAt(pos, nhin, len) else CFrame.lookAt(pos, nhin)
		return if lan then cf * CFrame.Angles(0, 0, math.rad(lan)) else cf
	end
	-- điểm phải thấy rõ + những vật được phép nằm trong đường nhìn
	function G.canThay(m, cam: Vector3?): ({ Vector3 }, { Instance })
		local g = GOC_MOI[m.loai]
		local bo: { Instance } = {}
		boQua(bo, m.a)
		for _, x in m.giuDs or {} do
			boQua(bo, x)
		end
		for _, x in G.vatGiu(m) do
			table.insert(bo, x)
		end
		if g.tuDo then
			return {}, bo
		end
		local a = m.a
		return if g.diem then g.diem(m) else (if a.trangThai == "nam" or a.trangThai == "leo" then { diemDau(a) } else diemNguoi(a, cam)), bo
	end
	-- đạo cụ của cú máy này: không ẩn, không tính là vật chắn
	function G.vatGiu(m): { Instance }
		local g = m and GOC_MOI[m.loai]
		local ds: { Instance } = {}
		for _, x in { m and m.a, m and m.b } do
			if x and x.trenXe and x.xe and x.xe.model then
				table.insert(ds, x.xe.model) -- con thú / chiếc xe đang cưỡi: không bao giờ ẩn
			end
		end
		if not g then
			return ds
		end
		if g.dc and daoCu(g.dc) then
			table.insert(ds, daoCu(g.dc).model)
		end
		if g.coQuai then
			local q = khongLo(m)
			if q then
				table.insert(ds, q.model)
			end
		end
		if g.vat and m.b and m.b._vatBay then
			table.insert(ds, m.b._vatBay)
		end
		return ds
	end
	-- bao nhiêu điểm bị chắn; vật ẩn được chỉ tính nhẹ (sẽ được ẩn), người / quái chắn mặt tính nặng
	function G.chan(m, cf: CFrame): number
		local diem, bo = G.canThay(m, cf.Position)
		local n = 0
		local boT = table.clone(bo)
		for _, x in C.danhSach do
			table.insert(boT, x.model) -- người phụ đã có bước ẩn riêng
		end
		tiaChe.FilterDescendantsInstances = boT
		for _, p in diem do
			local tu = cf.Position - p
			local kq = workspace:Raycast(p, tu - tu.Unit * 0.4, tiaChe)
			if chanThat(kq) then
				n += if G.anDuoc((kq :: RaycastResult).Instance, p.Y - 2) then 0.15 else 1
			end
		end
		if #diem > 0 and not GOC_MOI[m.loai].diem then
			for _, x in m.giuDs or {} do
				if con(x) and nguoiCheMat(cf.Position, x, m.a) then
					n += 2
				end
			end
		end
		if trongNguoi(cf.Position) then
			n += 2
		end
		return n
	end
	-- thử cú máy trước khi cắt: đủ người / vật chưa, bên nào thoáng. Không được thì trả tên góc thay
	function G.thu(m): string?
		local g = GOC_MOI[m.loai]
		m.ben = m.ben or 1
		m._lyDo, m.giuDs, m.lech, m.chotBen, m._goc, m._k, m._fChay, m._ra = nil, nil, 0, nil, nil, nil, nil, nil
		if not m.a or not con(m.a) or not g.can(m) then
			return g.thay
		end
		local tot, itNhat = nil, math.huge
		for _, b in (if m.chotBen then { m.ben } else { m.ben, -m.ben }) do
			m.ben = b
			for _, l in { 0, 12, -12, 24, -24 } do
				local n = math.abs(l) / 100 + (if b == m.ben then 0 else 0.05)
				for _, t in { 0.1, g.lau * 0.55, g.lau } do
					m._gia = t
					local ok, cf = pcall(G.dung, m, l, 0)
					n += if ok and cf then G.chan(m, cf) else 5
					if ok and cf and #(m.giuDs or {}) >= 2 and (C.neVatCan(cf, m.a.head.Position).Position - cf.Position).Magnitude > 2.5 then
						n += 0.8 -- máy bị vật cản đẩy sát vào lưng người đứng trước
					end
				end
				if n < itNhat then
					tot, itNhat = { b, l }, n
				end
				if itNhat < 0.02 then
					break
				end
			end
			if itNhat < 0.02 then
				break
			end
		end
		m._gia, m._goc, m._k, m._fChay, m._ra = nil, nil, nil, nil, nil
		if not tot or itNhat >= 2 then
			m._lyDo = itNhat
			return g.thay
		end
		m.ben, m.lech = tot[1], tot[2]
		return nil
	end
	-- gọi trong cat(): đổi sang góc thay nếu không quay được
	function G.vao(m)
		G.traXep()
		G.bong(0)
		nguaDau(nil, nil)
		-- đang cưỡi thú: góc thường tính theo người đứng nên sẽ ẩn mất con thú -> dùng góc cưỡi thú
		if m.a and m.a.trenXe and m.a.xe and m.a.xe.thu and not GOC_THU[m.loai] then
			m.loai = "cuoithu"
		end
		if m.loai == "cuoithu" then
			G.lanThu = (G.lanThu or 0) + 1
			m.canThu = G.lanThu % 2 == 0
		end
		for _ = 1, 3 do
			if not GOC_MOI[m.loai] then
				break
			end
			local ok, thay = pcall(G.thu, m)
			if not ok then
				warn("[LOI MAY QUAY] goc moi " .. tostring(m.loai) .. ": " .. tostring(thay))
				thay = "can2"
			end
			if not thay then
				if GOC_MOI[m.loai].nguaDau then
					nguaDau(m.a, GOC_MOI[m.loai].nguaDau)
				end
				break
			end
			print(string.format("[GOC MOI] %s khong hop -> %s (%s)", m.loai, thay, if m._lyDo then string.format("chan %.1f", m._lyDo) else "thieu nguoi / vat"))
			G.traXep()
			m.loai, m.giuDs, m.matRo, m.canMat = thay, nil, nil, nil
		end
		hieu.vatGiu = G.vatGiu(m)
	end
	function G.tinh(m): CFrame?
		local g = GOC_MOI[m.loai]
		if hieu.chiaDoi then
			M.khongAnAi(m)
		end
		hieu.vatGiu = G.vatGiu(m)
		local cf = G.dung(m, m.lech or 0, 0)
		if not cf then
			return nil
		end
		m.ne = m.ne or { 0, 0 } -- để bước ẩn người thừa của M.tinhCam chạy
		local now = os.clock()
		if not g.tuDo and not M.chiDanCanh and now > (m._soat or 0) then
			m._soat = now + 0.1
			local hong = G.chan(m, cf) >= 2
			m._hong = if hong then (m._hong or 0) + 1 else 0
			if m._hong >= 3 then
				-- đang quay mà bị chắn: đổi ngay sang góc thay
				print(string.format("[DOI GOC] %s -> %s (bi chan)", m.loai, g.thay))
				m.loai, m.giuDs, m.ne, m._hong, m.canMat, m._fov = (if GOC_MOI[g.thay] then "can2" else g.thay), nil, nil, 0, true, nil
				m.t0 = now
				hieu.vatGiu = nil
				G.bong(0)
				nguaDau(nil, nil)
				local cf2 = M.tinhCam(m)
				camera.FieldOfView = M.fov(m)
				return cf2
			end
		end
		return C.neVatCan(cf, if g.diem then cf.Position + cf.LookVector * 8 else m.a.head.Position)
	end

	------------------------------------------------ TỰ CHỌN góc mới theo việc đang diễn (không cần kịch bản ghi)
	-- k: hành động không dấu; trả { loai, a?, b? }
	local THEO_HD = {
		{ "^quai .*hien sau lung", "quaisau" }, { "^quai khong lo hien sau lung", "quaisau" }, { "^quai troi len", "bongden" },
		{ "^quai hien truoc mat", "loquai" }, { "^gap quai", "loquai" }, { "^bi quai duoi", "quaiduoi" },
		{ "^doi chong hop", "doinang" }, { "^doi khoi hop", "doinang" }, { "^vac chong hop", "doinang" },
		{ "^keo co", "docday" }, { "^keo day voi", "docday" }, { "^vat tay", "matban" }, { "^cong .*hien ra", "xuyencong" }, { "^cong hien ra", "xuyencong" },
		{ "^viet bang", "nhinbang" }, { "^chi bang", "nhinbang" }, { "khong lo hien ra", "vatto" },
		{ "^buoc ra giua khan gia", "haihang" }, { "^khan gia", "haihang" }, { "^vuon tay", "vuontay" }, { "^vo toi", "vuontay" },
		{ "^bi danh bay", "baymat" }, { "^bay mat hut", "baymat" }, { "dung hinh$", "dongbang" }, { "dung hinh giua khong trung", "dongbang" },
		{ "^cuoi thu", "cuoithu" }, { "^nhay len lung thu", "cuoithu" }, { "^nhay cao", "batnhay" }, { "^bat cao", "batnhay" },
	}
	function G.theoViec(k: string, a): any
		if k == "dung hinh" then
			return nil -- "đứng hình" (đơ người) là hành động khác
		end
		for _, x in THEO_HD do
			if k:match(x[1]) then
				return { loai = x[2], a = a }
			end
		end
		local ten = k:match("^nem .- vao (.+)$")
		if ten and C.dienVien[ten] then
			return { loai = "bamvat", a = C.dienVien[ten], b = a }
		end
		if k:match("^roi") and (a.trangThai == "leo" or a.trangThai == "tren") then
			return { loai = "roicung", a = a }
		end
		return nil
	end
	-- câu thoại thường: đôi khi dùng góc nhiều lớp / nhiều người cho hình bớt phẳng. xx: 0..1 (theo số dòng kịch bản)
	function G.theoThoai(a, nghe, xx: number, cx: string?, lichSu: { string }): string?
		local hop: { string } = {}
		local function them(l: string)
			if not table.find(lichSu, l) then
				table.insert(hop, l)
			end
		end
		local dacBiet = false
		if a.trenXe then
			dacBiet = true
			them(if nghe and nghe.trenXe then "quavaithu" else "cuoithu")
			them("cuoithu")
		elseif a.trangThai == "leo" then
			them("leoxuong")
			them("leolen")
			dacBiet = true
		elseif a.trangThai == "nam" then
			them("namchech")
			dacBiet = true
		else
			local q = daoCu("quai")
			if q then
				local v = phang(q.nen.Position - a.root.Position)
				if v.Magnitude < 24 and v.Magnitude > 1 then
					dacBiet = true
					them(if v.Unit:Dot(huongMat(a)) < -0.45 then "quaisau" else "nhobe")
				end
			end
			for _, x in coMat() do
				if x ~= a and x.trangThai == "nam" and (x.root.Position - a.root.Position).Magnitude < 14 then
					them("kethang")
					dacBiet = true
					break
				end
			end
			if not dacBiet then
				local soRanh = #ranhGan(a, 45)
				if nghe then
					local _, d = toi(a, nghe)
					if d > 11 and d < 34 then
						them("quavaixa")
						them("quavaixa")
					end
				end
				if soRanh >= 1 then
					them("hailop")
				end
				if soRanh >= 2 then
					them("doinhin")
					them("hangnguoi")
				end
				if cx == "sohai" then
					them("gannguoi")
				elseif cx == "nhamhiem" or cx == "quyettam" then
					them("luotco")
				end
			end
		end
		if #hop == 0 or xx >= (if dacBiet then 0.6 else 0.26) then
			return nil
		end
		return hop[math.clamp(math.floor(xx / (if dacBiet then 0.6 else 0.26) * #hop) + 1, 1, #hop)]
	end
end

for l, g in GOC_MOI do
	CHAY_LAU[l] = g.lau
end
local GOC_MOT = { canguoi = true, satgan = true, sat = true, can2 = true, thap = true, trung = true, trung34 = true, nghieng = true, dacta = true, satdat = true, phanung = true,
	cannghieng = true, cannghiengthap = true, canngucrong = true, trungnghieng = true, trungvong = true, trungday = true, camtay = true,
	lao = true, laotrung = true, laothan = true, laotren = true, liavut = true, liangang = true, liadoc = true, thanlenmat = true,
	zoommat = true, dollyzoom = true, nghiengdan = true, xoayvong = true, truoc = true }
local NHIP_BUNG = { canguoi = true, satgan = true, sat = true, can2 = true, thap = true, trung = true, trung34 = true, nghieng = true, dacta = true, satdat = true, phanung = true,
	cannghieng = true, cannghiengthap = true, canngucrong = true, trungnghieng = true, quavai = true, vaisat = true, doi = true, trungdoi = true }
local function fovGoc(m): number
	local f = FOV[m.loai] or 60
	if m.loai == "quavai" and m.a and m.b and m.a.model.Parent and m.b.model.Parent then
		-- người nói cao khoảng 1/4 khung dù đứng gần hay xa
		local kc = (m.a.head.Position - m.b.head.Position).Magnitude + 3.6
		f = math.clamp(math.deg(2 * math.atan(3.5 / kc)), 20, 42)
	end
	if GOC_MOI[m.loai] then
		return m._fov or GOC_MOI[m.loai].fov
	elseif (m.loai == "liavut" or m.loai == "dollyzoom") and m._fov then
		f = m._fov -- tính cùng lúc dựng khung (dungGoc)
	elseif m.loai == "zoommat" then
		f = 62 - 38 * (1 - (1 - math.clamp(troiCua(m) / 0.15, 0, 1)) ^ 2) -- phóng vụt 62 -> 24 trong 0,15 giây
	elseif TAY_LAU[m.loai] and tayXong(m) then
		f = 50 -- đã cắt sang trung cảnh
	elseif LAO_LAU[m.loai] then
		local k = math.clamp(troiCua(m) / LAO_LAU[m.loai], 0, 1)
		f = 78 - (78 - f) * k
	elseif laDon(m) then
		f = 66 - 16 * donK(m) -- ống kính thu dần khi dồn tới mặt
	end
	return f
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
	for _, x in hieu.vatGiu or {} do -- đạo cụ của cú máy đang quay (quái, dây, bàn, cổng, bảng...)
		if p == x or p:IsDescendantOf(x) then
			return false
		end
	end
	if p:FindFirstAncestor("XeChay") then
		return false -- xe / thú cưỡi chỉ ẩn hiện cùng người cưỡi, không ẩn riêng (khỏi ngồi lơ lửng)
	end
	if p:FindFirstAncestor("DoVat") then
		-- 2026-12-25: đồ vật nằm không (chưa ai cầm) mà chắn ống kính thì cũng ẩn; đồ đang có người cầm thì giữ
		for _, x in C.danhSach do
			local ok, v = pcall(function()
				return C.doCam and C.doCam(x)
			end)
			if not ok or (v and (p == v or p:IsDescendantOf(v))) then
				return false
			end
		end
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
G.anDuoc = anDuoc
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
-- 2026-12-29: tường, bảng, vách (tấm phẳng lớn) mà máy và nhân vật đứng CÙNG MỘT PHÍA thì không thể che ai: không ẩn.
-- Trước đây tường ở mép khung bị ẩn -> hở trời, chữ phấn và đồng hồ lơ lửng
local function cungPhia(p: Instance, may: Vector3, nguoi: Vector3): boolean
	if not p:IsA("BasePart") then
		return false
	end
	local z = p.Size
	local mong = math.min(z.X, z.Y, z.Z)
	if mong > 3 or z.X + z.Y + z.Z - mong - math.max(z.X, z.Y, z.Z) < 5 then
		return false
	end
	local m, n = p.CFrame:PointToObjectSpace(may), p.CFrame:PointToObjectSpace(nguoi)
	local x, y
	if mong == z.X then
		x, y = m.X, n.X
	elseif mong == z.Y then
		x, y = m.Y, n.Y
	else
		x, y = m.Z, n.Z
	end
	if y < 0 then
		x, y = -x, -y
	end
	return x > mong / 2 + 0.05 and y > mong / 2
end
-- DỌN KHUNG HÌNH (2026-12-25, user: "camera tuyệt đối không được vướng vào vật"): xét TOÀN BỘ khối nằm trong hình chóp
-- từ ống kính tới nhân vật, không chỉ vài tia. Vùng giữa khung: ẩn mọi vật đứng trước nhân vật; mép khung: ẩn vật ở nửa gần máy.
local function donKhung(cf: CFrame, m, thapNhat: number, loai: { Instance }, giu: Instance?, het: number)
	local a = m.a
	local toan = m.loai == "toan" or m.loai == "toanthap" or m.loai == "toanbay" or m.loai == "nhom3" or m.loai == "thangtren"
	local dich = if a and a.model.Parent then a.head.Position else cf.Position + cf.LookVector * 14
	local kc = math.min((dich - cf.Position):Dot(cf.LookVector), 60)
	if kc < 1.5 then
		return
	end
	local tanY = math.tan(math.rad(math.min(M.fov(m) * 1.15, 100) / 2))
	local tanX = tanY * 16 / 9
	vungAn.FilterDescendantsInstances = loai
	local hop = workspace:GetPartBoundsInBox(cf * CFrame.new(0, 0, -kc / 2), Vector3.new(2 * tanX * kc, 2 * tanY * kc, kc), vungAn)
	for _, p in hop do
		if cungPhia(p, cf.Position, dich) then
			continue
		end
		if anVat[p] or p.Transparency >= 0.85 or not anDuoc(p, thapNhat, giu) then
			if anVat[p] then
				anVat[p].het = math.max(anVat[p].het, het)
			end
			continue
		end
		local vuong = false
		local h2 = p.Size / 2
		for _, ty in { 0.12, 0.3, 0.5, 0.7, 0.9 } do
			local z = kc * ty
			for _, ux in { -0.85, -0.4, 0, 0.4, 0.85 } do
				for _, uy in { -0.8, 0, 0.8 } do
					local l = p.CFrame:PointToObjectSpace(cf * Vector3.new(ux * tanX * z, uy * tanY * z, -z))
					local q = Vector3.new(math.clamp(l.X, -h2.X, h2.X), math.clamp(l.Y, -h2.Y, h2.Y), math.clamp(l.Z, -h2.Z, h2.Z))
					local c = cf:PointToObjectSpace(p.CFrame * q)
					local sau = -c.Z
					if sau > 0.05 and math.abs(c.X) <= tanX * sau and math.abs(c.Y) <= tanY * sau then
						local giua = math.abs(c.X) < 0.6 * tanX * sau and c.Y > -0.8 * tanY * sau
						if sau < kc * (if toan then 0.4 elseif giua then 1 else 0.85) - (if giua and not toan then 0.8 else 0) then
							vuong = true
						end
					end
					if vuong then
						break
					end
				end
				if vuong then
					break
				end
			end
			if vuong then
				break
			end
		end
		if vuong then
			local g = nhomAn(p)
			if not anVat[g] and not anVat[p] then
				print("[AN VAT] " .. g:GetFullName())
			end
			anMot(g, het)
			anMot(p, het)
		end
	end
end
-- sang cảnh mới: trả vật đã ẩn của cảnh cũ ngay ở khung hình đầu tiên (không hiện bụp giữa cảnh)
local function hetHanAn()
	local t = os.clock() - 1
	for _, v in anVat do
		v.het = t
	end
end
local function anCheMay(cf: CFrame, diem: { Vector3 }, bo: { Instance }, giu: Instance?, m: any?)
	local now = os.clock()
	local het = now + 3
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
	if m then
		donKhung(cf, m, thapNhat, loai, giu, het)
	end
	-- máy lọt trong bụi cây / sát cột: ẩn luôn vật đang ôm lấy ống kính
	vungAn.FilterDescendantsInstances = loai
	for _, p in workspace:GetPartBoundsInRadius(cam, 1.3, vungAn) do
		if not (diem[1] and cungPhia(p, cam, diem[1])) and anDuoc(p, thapNhat, giu) then
			anMot(nhomAn(p), het)
		end
	end
	for q, v in anVat do
		if v.het < now or (diem[1] and cungPhia(q, cam, diem[1])) then
			traAn(q, v)
			anVat[q] = nil
		end
	end
end

-- các cách né khi bị che: xoay quanh nhân vật, rồi nâng máy lên
local THU_NE = { { 0, 0 }, { 30, 0 }, { -30, 0 }, { 60, 0 }, { -60, 0 }, { 0, 2.2 }, { 30, 2.2 }, { -30, 2.2 },
	{ 95, 0 }, { -95, 0 }, { 0, 4.5 }, { 60, 4.5 }, { -60, 4.5 }, { 130, 1.5 }, { -130, 1.5 } }

-- KHÔNG AI ĐỨNG GIỮA MÁY VÀ NHÂN VẬT (2026-12-25, user: "tuyệt đối không bị nhân vật / vật cản góc quay"), tính TỪNG khung hình:
-- ai lọt vào hình chóp nhìn phía trước nhân vật thì máy tiến thẳng qua người đó (người đó ra sau ống kính), ống kính mở rộng bù cỡ khung.
-- Trả về: quãng phải tiến (0 = thoáng), khoảng cách máy -> đầu nhân vật
local thanCache: { [any]: { luc: number, ds: { BasePart } } } = {}
local function thanNguoi(x): { BasePart }
	local c = thanCache[x]
	if not c or c.luc < os.clock() then
		local ds: { BasePart } = {}
		for _, p in x.model:GetDescendants() do
			if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" and p.Size.Magnitude > 0.3 then
				table.insert(ds, p)
			end
		end
		c = { luc = os.clock() + 2, ds = ds }
		thanCache[x] = c
	end
	return c.ds
end
local GAN_NHAT = 1.7 -- không tiến sát mặt hơn mức này
local function quangTien(cf: CFrame, m, ong: number?): (number, number)
	local a = m.a
	local kc = -cf:PointToObjectSpace(a.head.Position).Z
	local tanY = math.tan(math.rad((ong or fovGoc(m)) * 1.1 / 2))
	local tanX = tanY * 16 / 9
	local tien = 0
	local gan = if ong then kc * 0.65 else kc - 0.6 -- góc riêng: chỉ né người đứng gần ống kính, người đứng cạnh chủ thể thì giữ
	for _, x in coMat() do
		if x ~= a and x ~= m.giuB then
			local g = -cf:PointToObjectSpace(x.root.Position).Z
			if g > -7 and g < kc + 7 then
				-- xét TỪNG bộ phận (tay vung, chân người nằm, tóc, áo...), hộp thật của nó theo hướng máy
				for _, p in thanNguoi(x) do
					if p.Transparency < 0.85 and p.LocalTransparencyModifier < 0.85 then
						local pc, h = p.CFrame, p.Size / 2
						local q = cf:PointToObjectSpace(pc.Position)
						local sau = -q.Z
						local rx, ry, rz = pc.RightVector * h.X, pc.UpVector * h.Y, pc.LookVector * h.Z
						local lz = math.abs(rx:Dot(cf.LookVector)) + math.abs(ry:Dot(cf.LookVector)) + math.abs(rz:Dot(cf.LookVector))
						local xa = sau + lz
						if xa > 0.05 and sau < gan and xa + 0.12 > tien then
							local lx = math.abs(rx:Dot(cf.RightVector)) + math.abs(ry:Dot(cf.RightVector)) + math.abs(rz:Dot(cf.RightVector))
							local ly = math.abs(rx:Dot(cf.UpVector)) + math.abs(ry:Dot(cf.UpVector)) + math.abs(rz:Dot(cf.UpVector))
							if math.abs(q.X) - lx < tanX * xa and math.abs(q.Y) - ly < tanY * xa then
								tien = xa + 0.12
							end
						end
					end
				end
			end
		end
	end
	return tien, kc
end
-- góc riêng người dùng tự đặt: giữ nguyên hướng nhìn + cỡ người, chỉ đẩy máy qua vai / tóc người đứng lấn vào khung
-- ẨN NHÂN VẬT PHỤ KHÔNG CẦN TRONG CÚ MÁY (2026-12-25, user yêu cầu): ai đứng trước / cạnh / lấn vào khung mà không phải
-- người đang quay thì ẩn từ khung hình ĐẦU của cú máy, sang cú khác thì hiện lại nguyên vẹn. Chỉ đổi thuộc tính hiển thị
-- phía máy quay và ghi lại giá trị cũ từng khối: không gỡ, không tải lại đồ nên không mất mặt / quần áo.
local anNguoi: { [any]: { cu: { [Instance]: any }, vat: Instance? } } = {}
local anCuaM: any = nil
-- 0,99 chứ không phải 1: ẩn hẳn thì Roblox bỏ lớp da / áo đã dựng, lúc hiện lại có 1 khung hình mặt xám đen
local AN_MUC = 0.99
local function anMotNguoi(a)
	local g = anNguoi[a]
	if not g then
		g = { cu = {}, vat = nil }
		anNguoi[a] = g
		pcall(function()
			g.vat = C.doCam and C.doCam(a) -- đồ đang cầm / đội trên đầu ẩn cùng người
		end)
	end
	local function an1(q: Instance)
		if q:IsA("BasePart") then
			if q.LocalTransparencyModifier < 0.98 then
				if g.cu[q] == nil then
					g.cu[q] = { q.LocalTransparencyModifier, q.CastShadow }
				end
				q.LocalTransparencyModifier = AN_MUC
				q.CastShadow = false
			end
		elseif q:IsA("Decal") or q:IsA("Texture") then
			if q.LocalTransparencyModifier < 0.98 then
				if g.cu[q] == nil then
					g.cu[q] = { q.LocalTransparencyModifier }
				end
				q.LocalTransparencyModifier = AN_MUC
			end
		elseif ((q:IsA("SurfaceGui") or q:IsA("BillboardGui")) and q.Name ~= "BongThoai") or q:IsA("ParticleEmitter") or q:IsA("Light")
			or q:IsA("Trail") or q:IsA("Beam") or q:IsA("Highlight") then
			if (q :: any).Enabled then
				g.cu[q] = { true };
				(q :: any).Enabled = false
			end
		end
	end
	for _, q in a.model:GetDescendants() do -- quét lại mỗi khung: mặt / hiệu ứng mới tạo lúc đang ẩn cũng ẩn theo
		an1(q)
	end
	if a.xe and a.xe.model then
		for _, q in a.xe.model:GetDescendants() do
			an1(q)
		end
	end
	if g.vat and g.vat.Parent then
		an1(g.vat)
		for _, q in g.vat:GetDescendants() do
			an1(q)
		end
	end
end
-- giay: trong ngần ấy giây không ẩn lại (đang diễn "biến mất" / "hiện ra")
function M.hienNguoi(a, giay: number?)
	if giay then
		(a :: any)._khongAnDen = os.clock() + giay
	end
	local g = anNguoi[a]
	if not g then
		return
	end
	anNguoi[a] = nil
	for q, v in g.cu do
		pcall(function()
			if q:IsA("BasePart") then
				q.LocalTransparencyModifier = v[1]
				q.CastShadow = v[2]
			elseif q:IsA("Decal") or q:IsA("Texture") then
				q.LocalTransparencyModifier = v[1]
			else
				(q :: any).Enabled = true
			end
		end)
	end
end
function M.hienNguoiHet()
	for _, a in C.danhSach do
		M.hienNguoi(a)
	end
	anCuaM = nil
end
local QUET_RONG = { liangang = true, liavut = true, liadoc = true, thanlenmat = true, xoayvong = true, keora = true, truotngang = true, caulen = true,
	trungvong = true, trungday = true, nghiengdan = true, dollyzoom = true, zoommat = true, lao = true, laotrung = true, laothan = true,
	laotren = true, laocheo = true, camtay = true }
-- cf: khung máy của cú m · chu: người được quay · ong: góc ống kính
local function locNguoi(cf: CFrame, m, chu, ong: number)
	local moi = anCuaM ~= m
	if moi then
		anCuaM = m
		m._can = {}
		m._thay = {} -- ai đã lên hình ở góc này
	end
	local rieng = m.kieu == "rieng"
	local doi = HAI_NGUOI[m.loai] or m.loai == "quavai" or QUA_VAI_B[m.loai] or m.loai == "pov" or m.loai == "lung"
	local moi1 = GOC_MOI[m.loai]
	local rong = rieng or (moi1 ~= nil and moi1.rong == true) or m.loai == "toan" or m.loai == "toanthap" or m.loai == "toanbay" or m.loai == "nhom3" or m.loai == "thangtren"
		or not (doi or moi1 ~= nil or GOC_MOT[m.loai] or QUET_RONG[m.loai] or TAY_LAU[m.loai] or m.loai == "cando" or m.loai == "candothap")
	local kcA = -cf:PointToObjectSpace(chu.head.Position).Z
	if kcA < 0.5 then
		if not moi1 then
			return
		end
		kcA = 10
	end
	if moi1 and moi1.sau then
		kcA += moi1.sau -- nhìn từ trên cao: người dưới chân vách cũng là người thừa
	end
	for _, x in m.giuDs or {} do
		kcA = math.max(kcA, -cf:PointToObjectSpace(x.head.Position).Z)
	end
	if doi and m.b and m.b.model.Parent then
		kcA = math.max(kcA, -cf:PointToObjectSpace(m.b.head.Position).Z)
	end
	local tanY = math.tan(math.rad(math.min(ong * 1.12, 110) / 2))
	local tanX = tanY * 16 / 9
	local can = {} -- người vẫn đứng gần chủ thể đang diễn chung (ôm, đánh, cõng): giữ lại
	for _, x in coMat() do
		local ax = x :: any
		if x == chu or (doi and x == m.b) or (m.giuDs and table.find(m.giuDs, x)) or os.clock() < (ax._khongAnDen or 0) then
			can[x] = true
		elseif (ax._dangLam or 0) and ax._dangLam and (chu :: any)._dangLam and (x.root.Position - chu.root.Position).Magnitude < 2.8 then
			can[x] = true
		end
	end
	for _, x in coMat() do
		if can[x] then
			if anNguoi[x] then
				M.hienNguoi(x)
			end
			continue
		end
		if not anNguoi[x] then
			local an = false
			local gx = -cf:PointToObjectSpace(x.root.Position).Z
			if (QUET_RONG[m.loai] or (moi1 and moi1.quet)) and not rong then
				an = gx > -12 and gx < kcA + 14 -- máy quét: không để ai lọt vào đường quét
			elseif gx > -8 and gx < kcA + 14 then
				-- một / hai người: lúc cắt cảnh ẩn cả người đứng ngang và ngay sau lưng; giữa cảnh chỉ ẩn khi sắp chắn (khỏi biến mất giữa khung)
				-- ai CHƯA lên hình mà sắp bước vào mép khung thì ẩn trước khi lọt vào (user 2026-12-25), sang góc khác hiện lại
				local chuaThay = not m._thay[x]
				local sauToi = if rong then kcA * 0.45 elseif moi or chuaThay then kcA + 6 else kcA + 0.5
				for _, p in thanNguoi(x) do
					local q = cf:PointToObjectSpace(p.Position)
					local bk = p.Size.Magnitude / 2
					local sau = -q.Z
					if sau + bk > 0.05 and sau - bk < sauToi and math.abs(q.X) - bk < tanX * (sau + bk) and math.abs(q.Y) - bk < tanY * (sau + bk) then
						an = true
						break
					end
				end
				if not an and rong then
					-- cảnh nhiều người: chỉ ẩn người chắn đúng mặt / ngực chủ thể
					tiaNguoi.FilterDescendantsInstances = { x.model }
					for _, p in { chu.head.Position, chu.root.Position + Vector3.new(0, 0.6, 0) } do
						if workspace:Raycast(cf.Position, p - cf.Position, tiaNguoi) then
							an = true
							break
						end
					end
				end
			end
			if not an and not rong and not m._thay[x] then
				-- đứng xa phía sau mà đang thấy trong khung: coi như đã lên hình (sau này không ẩn bụp giữa khung)
				local q = cf:PointToObjectSpace(x.root.Position)
				if q.Z < -0.5 and math.abs(q.X) < tanX * -q.Z and math.abs(q.Y) < tanY * -q.Z then
					m._thay[x] = true
				end
			end
			if an then
				print(string.format("[AN NGUOI] %s (dang quay %s, %s)", tostring(x.ten), tostring(chu.ten), tostring(m.loai or m.kieu)))
				anMotNguoi(x)
			end
		end
	end
	for x in anNguoi do
		if x.model.Parent and not can[x] then
			anMotNguoi(x)
		end
	end
end
-- đầu mỗi cú máy: hiện lại hết người của cú trước rồi mới xét
-- [CAT]: mốc cho bước dựng video, Roblox cần 1-3 khung hình mới vẽ xong người vừa ẩn / hiện (mất đầu, người thừa thoáng qua)
local catCuoi: any = nil
local function moCuMay(m)
	if catCuoi ~= m then
		catCuoi = m
		print("[CAT] doi cu may")
	end
	if anCuaM ~= m then
		for _, a in C.danhSach do
			M.hienNguoi(a)
		end
	end
end
function M.khongAnAi(m) -- kiểu máy không đi qua đạo diễn (cận / theo cũ, tường): không ẩn ai
	if anCuaM ~= nil then
		catCuoi = m
		print("[CAT] doi cu may")
		M.hienNguoiHet()
	end
end
-- người đang thật sự được quay ở góc riêng = người gần ĐIỂM NGẮM nhất (tên ghi trong lệnh chỉ là mốc đặt máy,
-- điểm ngắm có thể cách người đó mấy chục stud)
function M.chuRieng(r, nhin: Vector3)
	if r._chu == nil then
		local tot, dTot = r.a, math.huge
		for _, x in coMat() do
			local d = math.min((x.head.Position - nhin).Magnitude, (x.root.Position - nhin).Magnitude)
			if d < dTot then
				tot, dTot = x, d
			end
		end
		r._chu = tot
		print(string.format("[GOC RIENG] moc %s, quay %s (cach diem ngam %.1f)", tostring(r.a.ten), tostring(tot.ten), dTot))
	end
	return r._chu
end
-- góc riêng còn đúng việc không: nhóm lệnh sắp diễn có ai (người nói / người hành động) nằm trong khung không
function M.riengConDung(cf: CFrame, ong: number, lienQuan: { any }): boolean
	local tanY = math.tan(math.rad(ong / 2))
	local function thay(x): boolean
		if not x.model.Parent or (x :: any)._an then
			return false
		end
		local c = cf:PointToObjectSpace(x.head.Position)
		return c.Z < -0.8 and c.Z > -45 and math.abs(c.X) < -c.Z * tanY * 16 / 9 * 0.8 and math.abs(c.Y) < -c.Z * tanY * 0.85
	end
	for _, x in (if #lienQuan > 0 then lienQuan else coMat()) do
		if thay(x) then
			return true
		end
	end
	return false
end
function M.locRieng(cf: CFrame, r) -- góc riêng: ẩn người thừa sát ống kính / che mặt chủ thể
	if r._chu and r._chu.model.Parent then
		moCuMay(r)
		pcall(locNguoi, cf, r, r._chu, r.ong)
	end
end
function M.tienRieng(cf: CFrame, r): (CFrame, number)
	local chu = r._chu
	if not chu.model.Parent then
		return cf, r.ong
	end
	local tien, kc = quangTien(cf, { a = chu, loai = "can2" }, r.ong)
	if tien > 0 and kc - tien >= 2 then
		r._tien = math.max(r._tien or 0, tien)
	end
	local t = math.min(r._tien or 0, kc - 2)
	if t <= 0 then
		return cf, r.ong
	end
	local ong = math.min(math.deg(2 * math.atan(math.tan(math.rad(r.ong / 2)) * kc / (kc - t))), 85)
	return cf + cf.LookVector * t, ong
end
-- góc riêng người dùng tự đặt: chỉ xen vào khi có người khác che MẶT / NGỰC nhân vật (chắn giữa khung)
function M.mayRiengBiChan(cf: CFrame, a): boolean
	local ds = {}
	for _, x in coMat() do
		if x ~= a and not anNguoi[x] then
			table.insert(ds, x.model)
		end
	end
	if #ds == 0 or not a.model.Parent then
		return false
	end
	tiaNguoi.FilterDescendantsInstances = ds
	for _, p in { a.head.Position, a.root.Position + Vector3.new(0, 0.5, 0) } do
		local kq = workspace:Raycast(cf.Position, p - cf.Position, tiaNguoi)
		if kq and (kq.Instance :: BasePart).Transparency < 0.85 then
			return true
		end
	end
	return false
end
-- khung một người: quangTien đã lo người chắn, DaoDien KHÔNG tự kéo máy nữa (kéo lùi thì chui ngược qua người đứng sau máy,
-- kéo tới thì xuyên qua chính nhân vật -> khung trống); chỉ được lùi nhẹ khi tay / tóc chính nhân vật chạm ống kính
function M.mayMot(m): boolean
	return m ~= nil and m.kieu == "da" and GOC_MOT[m.loai] == true and m.a ~= nil 
end
-- qua vai: người đứng trước máy chiếm quá nửa khung hoặc quay mặt vào ống kính (tranh mất người nói) là hỏng
local function vaiHong(cf: CFrame, m): boolean
	local b = m.b
	if m.loai ~= "quavai" or not b or not b.model.Parent then
		return false
	end
	local c = cf:PointToObjectSpace(b.head.Position)
	local sau = -c.Z
	if sau < 0.8 then
		return false -- đã ở sau ống kính
	end
	local tanX = math.tan(math.rad(fovGoc(m) / 2)) * 16 / 9
	local mep = (math.abs(c.X) - 0.9) / (sau * tanX) -- mép trong của đầu người đó (0 = giữa khung, 1 = mép khung)
	return mep < 0.55 or (mep < 1 and phang(cf.Position - b.head.Position).Unit:Dot(huongDau(b)) > 0.35)
end
-- né cho khung MỘT người: chỉ xê dịch quanh trước mặt, không vòng ra ngang tai / sau gáy, không nâng cao nhìn đỉnh đầu
local THU_MAT = { { 0, 0 }, { 14, 0 }, { -14, 0 }, { 0, 0.9 }, { 26, 0 }, { -26, 0 }, { 0, -0.8 }, { 20, 0.9 }, { -20, 0.9 }, { 38, 0.4 }, { -38, 0.4 },
	{ 0, 1.9 }, { 50, 0.6 }, { -50, 0.6 }, { 30, 1.9 }, { -30, 1.9 } }

-- chừa khoảng trống phía trước mặt (look room / bố cục 1/3): ngắm lệch về hướng nhân vật nhìn
local KHOANG_TRUOC = { canguoi = 1, sat = 0.55, can2 = 0.85, lao = 0.5, laotrung = 0.9, laothan = 1.4, laotren = 0.7, laocheo = 0.5, thap = 0.8, trung = 1.3 }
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
	local f = huongQuay(m)
	local ngang = phang(f - v * f:Dot(v))
	if ngang.Magnitude < 0.05 then
		return cf -- nhìn thẳng vào máy: để giữa khung
	end
	local lech = ngang.Unit * k * math.min(1, ngang.Magnitude * 1.5)
	return CFrame.lookAt(pos, tam + lech)
end

-- những điểm phải thấy rõ trong khung + những người được phép đứng sát máy
local function canThay(m, cam: Vector3?): ({ Vector3 }, { Instance })
	if GOC_MOI[m.loai] then
		return G.canThay(m, cam)
	end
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
	if GOC_MOI[m.loai] then
		moCuMay(m)
		return G.tinh(m)
	end
	if (GOC_THANG[m.loai] or (TAY_LAU[m.loai] and a and a.model.Parent and not tayXong(m))) and a and a.model.Parent then
		local cf = dungGoc(m, 0, 0)
		if cf then
			return cf
		end
	end
	local toan = (m.loai == "toan" or m.loai == "toanthap" or m.loai == "toanbay" or m.loai == "nhom3") and not laDon(m)
	if not toan and (not a or not a.model.Parent) then
		return nil
	end
	moCuMay(m)
	if hieu.chiaDoi then
		M.khongAnAi(m) -- đang chia đôi màn hình: cần cả hai người
	elseif a and a.model.Parent and not M.chiDanCanh and m.ne == nil then
		-- ẩn người thừa TRƯỚC khi chọn góc: khung đẹp nhất được giữ, máy không phải né / tiến sát vì họ nữa
		local cf0 = dungGoc(m, 0, 0)
		if cf0 then
			local ok, e = pcall(locNguoi, cf0, m, a, M.fov(m))
			if not ok then
				warn("[LOI MAY QUAY] an nguoi: " .. tostring(e))
			end
		end
	end
	-- 4 lần mỗi giây kiểm tra lại có bị che không (người, xe, tường, cây, máy kẹt trong vật)
	if not m.ne or os.clock() >= (m.kiemTra or 0) then
		m.kiemTra = os.clock() + 0.12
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
			local mot = GOC_MOT[m.loai]
			local boK = bo
			if mot then
				boK = table.clone(bo) -- người khác đã xét riêng bằng quangTien
				for _, x in coMat() do
					boQua(boK, x)
				end
			end
			local p = soChe(cf, diem, boK, if mot then a else nil) * 100 + math.abs(t[1]) / 30 + t[2] / 2.2
			-- người khác (không phải người được quay / người cố ý đứng trước máy) lấp ló sát ống kính cũng tính là chắn
			local dich = if toan then tamCoMat(m.a) + Vector3.new(0, 1, 0)
				elseif m.loai == "lung" and m.b and m.b.model.Parent then m.b.head.Position else a.head.Position
			p += chanKhung(cf, (dich - cf.Position).Magnitude, boK) * 40
			-- 2026-12-25: góc né phải còn thấy mặt. Người đang nói: ngang tai phạt nặng hơn bị che 2 điểm, sau gáy nặng hơn
			-- bị che 3 điểm; hạn chế nâng máy nhìn xuống đỉnh đầu. Người không nói thì phạt nhẹ hơn.
			if (m.matRo or m.canMat) and a.trangThai ~= "nam" then
				local toi = phang(cf.Position - a.head.Position)
				local d = if toi.Magnitude > 0.5 then toi.Unit:Dot(huongQuay(m)) else 1
				local doLech = math.deg(math.acos(math.clamp(d, -1, 1)))
				-- trong 25 độ: đẹp; quá 45 độ là mặt nghiêng; quá 70 độ coi như hỏng
				p += math.max(0, doLech - 25) * 1.2 + (if doLech > 45 then 120 else 0) + (if doLech > 70 then 400 else 0)
				p += if t[2] > 0 then t[2] * 26 else -t[2] * 12
				-- đầu phải nằm trong vùng giữa khung
				local c = cf:PointToObjectSpace(a.head.Position)
				local tanY = math.tan(math.rad(fovGoc(m) / 2))
				if c.Z > -0.5 or math.abs(c.X) > -c.Z * tanY * 16 / 9 * 0.55 or math.abs(c.Y) > -c.Z * tanY * 0.75 then
					if not (LAO_LAU[m.loai] or CHAY_LAU[m.loai]) then
						p += 150
					end
				end
			end
			if vaiHong(cf, m) then
				p += 170
			end
			if GOC_MOT[m.loai] then
				local tien, kc = quangTien(cf, m)
				if tien > 0 then
					p += if kc - tien < GAN_NHAT then 500 else 45 + tien * 12
				end
			end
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
			if m.ne == nil then
				hetHanAn()
			end
			pcall(anCheMay, goc, dg, bg, if m.vatTruoc then m.vatTruoc else m.vat, m)
		end
		local dangDung = m.ne or THU_NE[1]
		local truocNe = dangDung
		-- vừa đổi góc né xong: giữ yên 1 giây, không nhảy qua nhảy lại theo từng cử động tay (trừ khi bị che kín / máy kẹt)
		local khoaNe = m.ne ~= nil and os.clock() < (m.khoaNe or 0)
		if khoaNe and cham(dangDung) >= 300 then
			khoaNe = false -- người khác vừa bước chắn trước ống kính: đổi góc ngay, không chờ
			m._doiKieu = 0
		end
		if not khoaNe and dangDung ~= THU_NE[1] and cham(THU_NE[1]) < 60 then
			-- vật che đã ẩn: về lại đúng góc kịch bản
			dangDung = THU_NE[1]
			m.neLuot = nil
		end
		local diemHT = cham(dangDung)
		if diemHT >= (if khoaNe then 500 else 75) then
			-- đang bị che: chọn góc né tốt nhất
			local tot, totDiem = dangDung, diemHT
			for _, t in (if GOC_MOT[m.loai] then THU_MAT else THU_NE) do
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
		-- 2026-12-25: né hết cách mà vẫn vướng / không rõ mặt -> đổi hẳn sang khung sát hơn trước mặt người chính
		if not toan and not khoaNe and os.clock() > (m._doiKieu or 0) and a.trangThai ~= "nam" and cham(dangDung) >= 75 then
			m._doiKieu = os.clock() + 0.8
			local loaiCu, bCu, noiCu, neTot, loaiTot, diemTot = m.loai, m.b, m.canMat, dangDung, m.loai, cham(dangDung)
			for _, l2 in { "can2", "sat", "satgan", "dacta" } do
				m.loai, m.canMat = l2, true
				for _, t in THU_MAT do
					local d = cham(t) + 5
					if d < diemTot then
						neTot, loaiTot, diemTot = t, l2, d
					end
				end
				if diemTot < 60 then
					break
				end
			end
			m._tien = nil
			m.loai, m.canMat, m.b = loaiTot, if loaiTot == loaiCu then noiCu else true, bCu
			if loaiTot ~= loaiCu then
				print(string.format("[DOI GOC] %s -> %s", loaiCu, loaiTot))
				m.neLuot = nil
			end
			dangDung = neTot
		end
		if m.ne == nil or dangDung ~= truocNe then
			m.khoaNe = os.clock() + (if GOC_MOT[m.loai] then 0.5 else 1)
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
	m._bu = nil
	if GOC_MOT[m.loai] then
		-- nhân vật chính luôn nằm đúng giữa theo chiều ngang
		local q = cf:PointToObjectSpace(a.head.Position)
		if -q.Z > 0.5 and not (a.trangThai == "nam" and m._namToan) and not (m.loai == "liavut" or m.loai == "liangang") then
			cf = CFrame.new(cf.Position) * CFrame.Angles(0, -math.atan2(cf.RightVector:Dot(a.head.Position - cf.Position), -q.Z) * 0.92, 0) * cf.Rotation
		end
		local tien, kc = quangTien(cf, m)
		if tien > (m._tien or 0) then
			m._tien = tien -- chỉ tiến, không lùi lại giữa cảnh (khỏi giật)
		end
		if tien > 0 and kc - tien < GAN_NHAT and os.clock() > (m._gapLuc or 0) then
			-- tiến qua cũng không thoát: chọn lại góc NGAY ở khung hình kế tiếp
			m._gapLuc = os.clock() + 0.1
			m.kiemTra, m.khoaNe, m._doiKieu = 0, 0, 0
		end
		if m._tien then
			local moi = math.max(kc - m._tien, if a.trangThai == "nam" then math.min(3.2, kc) else GAN_NHAT)
			if moi < kc then
				local d = (a.head.Position - cf.Position).Unit
				-- tiến theo hướng tới đầu, giữ hướng nhìn; ngắm hạ dần về mặt để mặt vẫn giữa khung
				local pos = a.head.Position - d * ((a.head.Position - cf.Position).Magnitude * moi / kc)
				cf = CFrame.new(pos) * cf.Rotation
				m._bu = kc / moi
			end
		end
	else
		cf = chuaKhoang(cf, m)
	end
	if a and a.model.Parent and a.trangThai == "dung" then
		local san = a.root.Position.Y - (a.caoGoc or 3) + 0.6
		if cf.Position.Y < san then
			cf = cf + Vector3.new(0, san - cf.Position.Y, 0)
		end
	end
	return C.neVatCan(cf, if toan then tamCoMat(m.a) + Vector3.new(0, 1, 0) else a.head.Position)
end

function M.fov(m): number
	local f = fovGoc(m)
	if NHIP_BUNG[m.loai] and not M.chiDanCanh then
		-- máy gần như đứng yên như kênh Zoomy: vào cảnh êm (2,5% trong 0,4 giây) rồi tiến rất chậm vào mặt
		-- (trước 2026-12-25 bung 8% trong 0,2 giây -> người dùng thấy chuyển máy gấp)
		local t = troiCua(m)
		local k = 1 - math.clamp(t / 0.4, 0, 1)
		f *= 1 + 0.025 * k * k - math.min(t, 5) * 0.011
	end
	if m._bu then
		f = math.min(math.deg(2 * math.atan(math.tan(math.rad(f / 2)) * m._bu)), 82)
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
	-- tia nổ không bao giờ được đè lên mặt ai: đẩy ra cạnh đầu, hết chỗ thì chỉ chớp + rung
	local bk = math.min(vs.X, vs.Y) * 0.42 * 0.5
	local tam2 = s :: Vector2
	local deMat = false
	for _ = 1, 6 do
		deMat = false
		for _, x in C.danhSach do
			local h = x.head and x.head.Parent and viTriManHinh(x.head.Position)
			local mep = h and viTriManHinh(x.head.Position + camera.CFrame.RightVector * (x.head.Size.Y * 0.75))
			if h and mep and h.X > 0 and h.X < vs.X and h.Y > 0 and h.Y < vs.Y then
				local can = (mep - h).Magnitude + bk
				local d = tam2 - h
				if d.Magnitude < can - 1 then
					deMat = true
					local u = if d.Magnitude > 4 then d.Unit else Vector2.new(if h.X > vs.X / 2 then -0.9 else 0.9, 0.44)
					tam2 = h + u * can
				end
			end
		end
		if not deMat then
			break
		end
	end
	s = tam2
	if deMat or tam2.X < 0 or tam2.X > vs.X or tam2.Y < 0 or tam2.Y > vs.Y then
		M.chop(Color3.new(1, 1, 1), 0.45)
		if C and C.rung then
			pcall(C.rung, 0.25, 1.1)
		end
		return
	end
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
local CAN = { satgan = true, sat = true, lao = true, laotrung = true, laotren = true, laocheo = true, can2 = true, quavai = true, quavaicao = true, vaisat = true, vaitren = true, dayvai = true, trung34 = true, trungnghieng = true, trungvong = true, trungday = true, cannghieng = true, cannghiengthap = true, canngucrong = true, dacta = true, satdat = true, satdatrong = true, quavat = true, phanung = true, pov = true, thap = true, nghieng = true, tren = true, trung = true, doi = true }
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

local NGANG_MAT = { ben = true, sau = true, lung = true, lungrong = true, quavat = true, truotngang = true, xoayvong = true,
	toan = true, toanthap = true, toanbay = true, thangtren = true, keora = true, caulen = true, cando = true, candothap = true, tren = true, quavaicao = true, vaitren = true }
local function khongThayMat(m): boolean
	return NGANG_MAT[m.loai] == true and not laDon(m)
end
local function doiMat(a, b): boolean
	if not a or not b or not a.model.Parent or not b.model.Parent then
		return false
	end
	local v = phang(b.root.Position - a.root.Position)
	return v.Magnitude > 5.5 and v.Magnitude < 24 and v.Unit:Dot(huongMat(a)) > 0.4
end
-- QUA VAI như kênh Zoomy: hai người đứng vừa tầm mà chưa quay mặt vào nhau -> ai đang rảnh thì tự quay lại rồi mới quay qua vai
local function ranhQuay(x): boolean
	local y = x :: any
	return x.trangThai == "dung" and not y._dangDi and not y._dangLam and (y._ddLam or 0) == 0
end
ranhNguoi = ranhQuay
local function coTheQuaVai(a, b): boolean
	if not a or not b or not a.model.Parent or not b.model.Parent or b._an or a._an then
		return false
	end
	local v = phang(b.root.Position - a.root.Position)
	-- xa hơn 24 stud: máy phải đổi chỗ giữa cảnh (thử 2026-12-25), gần hơn 5,5: chỉ thấy đỉnh đầu
	return v.Magnitude > 5.5 and v.Magnitude < 24 and (v.Unit:Dot(huongMat(a)) > 0.4 or ranhQuay(a))
end
local function quayVaoNhau(a, b)
	for _, c in { { a, b }, { b, a } } do
		local x, y = c[1], c[2]
		local v = phang(y.root.Position - x.root.Position)
		if C.quayVe and ranhQuay(x) and v.Magnitude > 1 and v.Unit:Dot(huongMat(x)) < 0.85 then
			task.spawn(pcall, C.quayVe, x, y.root.Position, 0.18)
		end
	end
end
quayVao = quayVaoNhau
for l, g in GOC_MOI do
	if g.khuatMat then
		NGANG_MAT[l] = true
	end
end
-- 2026-12-25 (user: "không quay ngang nhân vật, chủ yếu quay nhân vật chính"): góc ngang / sau lưng / nhìn đỉnh đầu / có vật
-- tiền cảnh (kể cả viết sẵn trong kịch bản) đều đổi sang góc cùng ý mà thấy rõ mặt.
local function hopMat(m)
	local a, b = m.a, m.b
	if not a or not a.model.Parent or a.trangThai == "leo" then
		return
	end
	local l = m.loai
	if l == "ben" or l == "truotngang" or l == "sau" then
		m.loai = "truoc"
	elseif l == "lung" then
		-- nhìn theo: trọng tâm là người bị nhìn; người nhìn đang nói thì quay mặt người nói
		if not m.noi and b and b.model.Parent and not b._an then
			m.a, m.b = b, a
			m.loai = "can2"
		else
			m.loai = "trung34"
		end
	elseif l == "quavaicao" or l == "vaitren" or l == "lungrong" or l == "pov" or l == "vaisat" then
		m.loai = "can2"
	elseif l == "dayvai" then
		m.loai = "trungday"
	elseif l == "quavai" then
		if M.chiDanCanh then
			if not doiMat(a, b) then
				m.loai = "can2"
			end
		elseif coTheQuaVai(a, b) then
			quayVaoNhau(a, b)
		else
			m.loai = "can2"
		end
	elseif l == "tren" or l == "quavat" or l == "laocheo" then
		m.loai = if l == "laocheo" then "laotrung" else "thap"
	elseif HAI_NGUOI[l] then
		if not b or not b.model.Parent or b._an then
			m.loai = "trung34"
		else
			local kc = phang(b.root.Position - a.root.Position).Magnitude
			if m.noi or kc > 11 then
				m.loai = "trung34"
			end
		end
	elseif m.noi and (l == "keora" or l == "caulen" or l == "thangtren") then
		m.loai = "trungday"
	end
	if m.loai ~= l then
		m.matRo, m.canMat = nil, nil
	end
end
local function cat(m)
	m.t0 = nil -- góc mới thử từ đầu cú máy
	m.ben = m.ben or (if RNG:NextNumber() < 0.5 then 1 else -1)
	G.vao(m) -- góc mới: đủ người / vật và không bị chắn thì quay, không thì đổi sang góc thay
	hopMat(m)
	m._f, m._cui, m.ne, m._doiKieu, m._tien, m._bu = nil, nil, nil, nil, nil, nil
	m.giuB = if m.loai == "quavai" or HAI_NGUOI[m.loai] then m.b else nil
	if m.a and m.canMat == nil then
		m.canMat = not khongThayMat(m) and not HAI_NGUOI[m.loai] and m.loai ~= "quavai" and m.loai ~= "pov" and m.loai ~= "nhom3"
			and not QUA_VAI_B[m.loai] and not TAY_LAU[m.loai]
	end
	if m.noi and m.canMat then
		m.matRo = true
	end
	m.kieu = "da"
	m.truc = true
	m.t0 = os.clock()
	m.ben = m.ben or (if RNG:NextNumber() < 0.5 then 1 else -1)
	-- tránh hai cảnh liền giống hệt nhau
	if not GOC_MOI[m.loai] then
		if hienTai and hienTai.loai == m.loai and hienTai.a == m.a then
			m.ben = -(hienTai.ben or 1)
		end
		giuTruc(m)
	end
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
	-- người nghe đứng sát mà đang rảnh thì quay mặt về người nói (như kênh gốc) -> qua vai ra lưng người nghe, không ra hai mặt cùng nhìn máy
	if m.noi and m.a and m.a.model.Parent and not M.chiDanCanh and C.quayVe then
		for _, x in coMat() do
			local v = phang(m.a.root.Position - x.root.Position)
			if x ~= m.a and v.Magnitude > 1.5 and v.Magnitude < 7 and x.trangThai == "dung" and not (x :: any)._dangDi and not (x :: any)._dangLam
				and ((x :: any)._ddLam or 0) == 0 and v.Unit:Dot(huongMat(x)) < 0.6 then
				task.spawn(pcall, C.quayVe, x, m.a.root.Position, 0.18)
			end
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

function M.quayMat(a)
	cat({ loai = "can2", a = a })
end

-- CÂN BẰNG KHO GÓC (D12, 2026-12-24): góc cơ bản ~60%; góc đặc biệt (nghiêng, lao, đặc tả, cú máy chạy...)
-- không lặp lại trong 6 cảnh liền nhau -> phim không đổi kiểu liên tục, không lạm dụng
local CO_BAN = { canguoi = true, sat = true, can2 = true, thap = true, trung = true, trung34 = true, quavai = true, doi = true, trungdoi = true,
	lung = true, toan = true, toanthap = true, sau = true, truoc = true, ben = true, tren = true, cantay = true, povtay = true,
	phanung = true, nhom3 = true, quavaicao = true, vaisat = true, lungrong = true, canngucrong = true }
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
		return ngauNhien(if RNG:NextNumber() < 0.8 then cb else db)
	end
	return ngauNhien(hop)
end

-- CẮT NHANH, THẤY MẶT NGƯỜI NÓI (2026-12-25, user duyệt; đo 23 video kênh mẫu: giữa khoảng 1,25 giây một góc)
-- NGANG_MAT: góc không thấy rõ mặt người được quay -> lúc họ đang nói chỉ được giữ một nhịp ngắn rồi cắt về mặt
local GOC_GAN = { satgan = true, sat = true, can2 = true, zoommat = true, dacta = true, cannghieng = true, cannghiengthap = true,
	canngucrong = true, nghieng = true, quavai = true, pov = true, vaisat = true, vaitren = true }
-- góc qua vai / góc nhìn thứ nhất chỉ thấy mặt khi hai người đứng gần và người nói đang quay về phía kia (đứng sát dưới 5,5 stud thì máy bị đẩy lên cao, chỉ thấy đỉnh đầu -> không dùng)
local function locMat(ds: { string }, a, b): { string }
	local ra = {}
	for _, l in ds do
		if not NGANG_MAT[l] and (doiMat(a, b) or not (l == "quavai" or l == "pov" or QUA_VAI_B[l])) then
			table.insert(ra, l)
		end
	end
	return if #ra > 0 then ra else { "can2", "thap", "trung34" }
end
-- góc kế tiếp của CÙNG người nói: đổi hẳn cỡ cảnh (cận <-> trung), không lao / không cú máy chạy dài
local function gocKe(nguon: { string }, a, b): string
	local tat, hop = locMat(nguon, a, b), {}
	for _, l in { "canguoi", "can2", "trung", "trung34", "sat" } do
		table.insert(tat, l)
	end
	local dangGan = hienTai ~= nil and hienTai.a == a and (GOC_GAN[hienTai.loai] or LAO_LAU[hienTai.loai]) and true or false
	for _, l in tat do
		if not LAO_LAU[l] and not HAI_NGUOI[l] and (not CHAY_LAU[l] or l == "zoommat") and (GOC_GAN[l] == true) ~= dangGan
			and not table.find(hop, l) then
			table.insert(hop, l)
		end
	end
	return chon(if #hop > 0 then hop else { "can2", "thap" }, a, b)
end
-- các mốc (giây) đổi góc trong một câu thoại dài duKien giây
local function mocCat(duKien: number, m, vietSan: boolean): { number }
	-- câu dưới ~3,2 giây giữ MỘT góc tới hết câu (kênh Zoomy); câu dài mới chia, mỗi góc khoảng 2 giây trở lên
	local buoc = math.clamp(M.nhip * 1.05, 1.6, 3)
	local n = if duKien < M.nhip * 1.55 then 1 else math.clamp(math.floor(duKien / buoc + 0.35), 2, 6)
	local moc = {}
	for i = 1, n - 1 do
		table.insert(moc, duKien * i / n)
	end
	if khongThayMat(m) then
		-- chưa thấy mặt người nói: tối đa 1,3 giây (cú máy viết sẵn 1,8 giây) là về mặt
		local tran = math.min(if GOC_MOI[m.loai] then math.max(1.8, GOC_MOI[m.loai].lau) elseif CHAY_LAU[m.loai] then 1.8 else 1.5, duKien * (if GOC_MOI[m.loai] then 0.7 else 0.5))
		tran = math.max(tran, 1.1)
		while moc[1] and moc[1] < tran + 1.4 do
			table.remove(moc, 1)
		end
		if duKien - tran >= 1.1 then
			table.insert(moc, 1, tran)
		end
	elseif vietSan and CHAY_LAU[m.loai] then
		-- cú máy người viết chọn (đẩy chậm, nghiêng dần...): cho chạy ít nhất 2 giây
		while moc[1] and moc[1] < 1.9 do
			table.remove(moc, 1)
		end
	end
	return moc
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
	-- "bục chiến thắng" là tên nơi chốn, không phải ăn mừng: bỏ phần nơi đến trước khi xét
	local viec = k:gsub("^dung o .*$", ""):gsub(" toi .*$", ""):gsub(" ve .*$", ""):gsub(" den .*$", ""):gsub(" o .*$", "")
	if coChu(viec, MUNG) then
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

-- 2026-12-25 theo tỉ lệ đo ở kênh Zoomy: ~70% một người trước mặt (ngực/hông trở lên), ~20% qua vai người nghe, còn lại toàn thân thấp.
-- Không còn góc ngang, sau lưng, nhìn đỉnh đầu, cận bàn chân trong kho tự chọn.
local GOC_THEO = {
	gian = { "lao", "thap", "nghieng", "laotrung", "canngucrong", "trungday" }, soc = { "lao", "sat", "laotrung", "dollyzoom", "zoommat" },
	mung = { "canguoi", "canguoi", "trung34", "canngucrong", "laotrung" },
	danh = { "canguoi", "canguoi", "trung", "laothan" }, nga = { "canguoi", "trung", "laothan" },
	nhanh = { "truoc", "laothan", "camtay", "trung" },
	di = { "truoc", "canguoi", "trung" }, hoi = { "sat", "can2", "canngucrong" }, chi = { "canguoi", "trung34", "trung" },
	buon = { "sat", "can2", "trungday" }, cuoi = { "sat", "thap", "nghieng", "cannghieng", "cannghiengthap", "canngucrong" },
	nhin = { "can2", "sat", "trung34" },
	khac = { "canguoi", "canguoi", "trung", "can2", "trung34", "canngucrong", "trungday" },
	tay = { "cantay", "trung34", "trung" },
	-- cảm xúc lời thoại
	tucgian = { "lao", "thap", "nghieng", "laotrung", "canngucrong", "trungday" }, ngacnhien = { "lao", "sat", "can2", "dacta", "zoommat" },
	sohai = { "lao", "sat", "can2", "trungnghieng", "dollyzoom", "camtay" },
	vui = { "canguoi", "thap", "can2", "sat", "canngucrong" }, buonthoai = { "sat", "can2", "trungday" }, khoc = { "sat", "can2", "thap", "trungday" },
	nhamhiem = { "nghieng", "thap", "trungnghieng", "cannghiengthap", "dacta", "nghiengdan" },
	tim = { "sat", "can2" }, thoai = { "canguoi", "canguoi", "can2", "sat", "trung34", "canngucrong", "thap" },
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
	-- 32 góc mới (2026-12-25)
	{ "^qua vai xa (.+)$", "quavaixa" },
	{ "^hai lop (.+)$", "hailop" },
	{ "^quai sau lung (.+)$", "quaisau" },
	{ "^nho be truoc quai (.+)$", "nhobe" },
	{ "^vat khong lo canh (.+)$", "vatto" },
	{ "^doi nang (.+)$", "doinang" },
	{ "^vuon tay (.+)$", "vuontay" },
	{ "^hang nguoi (.+)$", "hangnguoi" },
	{ "^ca doi nhin (.+)$", "doinhin" },
	{ "^qua mat ban (.+)$", "matban" },
	{ "^doc day (.+)$", "docday" },
	{ "^cuoi thu (.+)$", "cuoithu" },
	{ "^qua vai cuoi thu (.+)$", "quavaithu" },
	{ "^quai duoi (.+)$", "quaiduoi" },
	{ "^leo nhin len (.+)$", "leolen" },
	{ "^leo nhin xuong (.+)$", "leoxuong" },
	{ "^dinh cao nhin xuong (.+)$", "dinhcao" },
	{ "^bat nhay (.+)$", "batnhay" },
	{ "^bay mat hut (.+)$", "baymat" },
	{ "^nam bep (.+)$", "namchech" },
	{ "^ke thang (.+)$", "kethang" },
	{ "^xuyen cong (.+)$", "xuyencong" },
	{ "^nhin bang (.+)$", "nhinbang" },
	{ "^bam vat bay (.+)$", "bamvat" },
	{ "^dong bang (.+)$", "dongbang" },
	{ "^lo quai (.+)$", "loquai" },
	{ "^luot co (.+)$", "luotco" },
	{ "^may gan nguoi (.+)$", "gannguoi" },
	{ "^vong cung (.+)$", "vongcung" },
	{ "^bong den (.+)$", "bongden" },
	{ "^roi cung (.+)$", "roicung" },
	{ "^giua hai hang (.+)$", "haihang" },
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
		M.nhip = if k:match("nhanh") then 1.6 elseif k:match("cham") then 2.9 else 2.1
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
		-- đạo cụ của hành động sắp diễn (quái, cổng, bảng...) dựng trước khi máy cắt cảnh
		if l.loai == "hanhdong" and l.ai and l.ai.model.Parent and C.hd and C.hd.chuanBi then
			pcall(C.hd.lam, l.ai, C.khongDau(l.noiDung), l.noiDung, true)
		end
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
			return true
		end
		if M.chiDanCanh then
			return true
		end
		if M._may then
			-- câu cuối đã nói xong: giờ mới cẩu máy lên / kéo lùi như kịch bản
			local mk = M._may
			M._may = nil
			if mk.a and mk.a.model.Parent then
				cat(mk)
			end
		elseif not M._hetPhim and g[1] and g[1].loai == "cho" and hienTai and hienTai.a and C.doDaiNhom then
			-- chờ lâu giữa phim: đổi sang người đứng xem / góc khác, không để khung đứng im
			local ok, lau = pcall(C.doDaiNhom, g)
			if ok and lau and lau >= 2.4 then
				local ga = hienTai.a
				task.delay(math.min(M.nhip * 0.8, lau * 0.5), function()
					if token ~= toi or not M.bat or C.camKhoa() or not ga.model.Parent or conLaiChay(hienTai) > 0.3 then
						return
					end
					local x = canNhat(ga)
					if x and (x.root.Position - ga.root.Position).Magnitude < 40 then
						cat({ loai = "phanung", a = x })
					else
						cat({ loai = gocKe(GOC_THEO.khac, ga, nil), a = ga })
					end
				end)
			end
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
	M._may = nil
	local cauCuoi = noi ~= nil and M.cauCuoi == noi -- câu thoại cuối phim (hỏi người xem)
	-- độ dài dự kiến của nhóm (giọng đọc câu thoại / lệnh Chờ); nil = chỉ có hành động, không biết trước
	local duKien: number? = nil
	if hd and hd.ai and not noi and not M.chiDanCanh and C.khongDau(hd.noiDung):match("bien mat") then
		-- làn khói tan là khung trống: cắt sang mặt người đứng xem (không phụ thuộc nhóm lệnh kế tiếp)
		local mat = hd.ai
		task.delay(0.9, function()
			if not M.bat or C.camKhoa() or not hienTai or hienTai.a ~= mat or not mat._an then
				return
			end
			local tot, kc = nil, math.huge
			for _, x in coMat() do
				local d = (x.root.Position - mat.root.Position).Magnitude
				if x ~= mat and d < kc then
					tot, kc = x, d
				end
			end
			if tot then
				cat({ loai = "phanung", a = tot })
			end
		end)
	end
	if C.doDaiNhom then
		local ok, v = pcall(C.doDaiNhom, g)
		duKien = if ok then v else nil
	end
	local k = if hd then C.khongDau(hd.noiDung) else ""
	local loaiHD = if hd then phanLoaiHanhDong(k) else nil
	local b: any = nil
	if hd then
		b = nguoiTrongCau(k, hd.ai)
		if b and b._an then
			b = nil
		end
	end
	-- người nghe khi đang thoại
	local nghe: any = nil
	if noi then
		nghe = if nguoiNoiTruoc and nguoiNoiTruoc ~= a and nguoiNoiTruoc.model.Parent and not nguoiNoiTruoc._an then nguoiNoiTruoc else canNhat(a)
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
		ds = if gy.loai then { gy.loai } else { "can2", "sat", "trung34" }
		b = a
	elseif gy and gy.loai then
		ds = { gy.loai }
	elseif M._moCanh then
		ds = { "toanbay", "toan", "toanthap" } -- D7: vào bối cảnh mới có thể bay vào như flycam
	elseif dem >= 3 then
		ds = { "toan", "toanthap", "trung" }
	elseif soCanCanh >= 14 and not noi and RNG:NextNumber() < 0.5 then
		ds = { "laothan", "trung" }
	elseif noi then
		ds = GOC_THEO[gocCx(noi.cx) or ""] or GOC_THEO.thoai
		if loaiHD and loaiHD ~= "khac" and loaiHD ~= "nhin" then
			ds = GOC_THEO[loaiHD]
		end
		b = b or nghe
		if not M.chiDanCanh or not gy then
			ds = locMat(ds, a, b)
		end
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
	local truocA = if hienTai and hienTai.a and hienTai.a ~= chuThe and hienTai.a.model.Parent and not hienTai.a._an then hienTai.a else nil
	local xx = RNG:NextNumber()
	local treCat = 0
	if noi and not gy and not moCanh and truocA and truocA == nghe and chuThe == a then
		if xx < 0.08 and not table.find(lichSu, "liavut") and (truocA.root.Position - chuThe.root.Position).Magnitude < 25 then
			m.loai, m.b = "liavut", truocA
		elseif xx < 0.35 then
			treCat = 0.4
		elseif xx < 0.7 and coTheQuaVai(chuThe, nghe) and lichSu[1] ~= "quavai" and lichSu[2] ~= "quavai" and not cauCuoi then
			-- qua vai người nghe như kênh Zoomy (~20% cảnh thoại): chỉ khi hai người đang quay mặt vào nhau, đủ xa để không vướng
			m.loai, m.b = "quavai", nghe
		end
	elseif gy and (m.loai == "liavut" or m.loai == "liangang" or m.loai == "vongcung") then
		m.b = truocA or canNhat(chuThe)
	end
	m.nghe = nghe
	-- 32 góc mới: việc đang diễn có góc riêng của nó (quái, kéo co, cưỡi thú, ném...) hoặc câu thoại đổi sang góc nhiều lớp
	local xx2 = RNG:NextNumber()
	if not gy and not moCanh and not cauCuoi then
		local viec = nil
		for _, l in g do
			if not viec and l.loai == "hanhdong" and l.ai then
				viec = G.theoViec(C.khongDau(l.noiDung), l.ai)
			end
		end
		if not viec and hd and chuThe.trangThai == "leo" then
			viec = { loai = if xx2 < 0.5 then "leoxuong" else "leolen", a = chuThe }
		end
		if viec and (dem < 3 or viec.loai ~= "batnhay") then
			m.loai, m.a, m.b, treCat = viec.loai, viec.a, viec.b, 0
			chuThe = viec.a
			m.noi = noi ~= nil and chuThe == a
		elseif noi and chuThe == a and dem < 3 and m.loai ~= "quavai" and m.loai ~= "liavut" then
			local l2 = G.theoThoai(a, nghe, xx2, gocCx(noi.cx), lichSu)
			if l2 then
				m.loai = l2
				m.b = nghe
			elseif truocA and truocA == nghe and xx2 > 0.93 and not table.find(lichSu, "vongcung") then
				m.loai, m.b = "vongcung", nghe
			end
		end
	end
	local gocViec = GOC_MOI[m.loai] ~= nil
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
	if gy and not noi and m.loai == "quavai" and m.b and not m.b._an then
		local v = phang(m.b.root.Position - m.a.root.Position)
		if v.Magnitude > 1.5 and v.Unit:Dot(huongMat(m.a)) < 0 then
			m.loai, m.b = "trung34", nil
		end
	end
	-- "biến mất": đang quay đúng người đó thì giữ nguyên góc cho người xem thấy trọn làn khói (khỏi cắt hai lần trong 0,6 giây)
	local giuKhoi = hd and not noi and not gy and hienTai and hienTai.a == chuThe and not khongThayMat(hienTai) and not GOC_GAN[hienTai.loai]
		and not LAO_LAU[hienTai.loai] and k:match("bien mat") ~= nil
	local dangNoi = noi ~= nil and chuThe == a
	if dangNoi and cauCuoi and not M.chiDanCanh then
		-- CÂU CUỐI PHIM: nói thì quay gần thấy rõ mặt; cẩu máy lên / kéo lùi để dành tới lúc nói xong (lên nửa chừng thôi)
		M._hetPhim = true
		if khongThayMat(m) or HAI_NGUOI[m.loai] then
			if m.loai == "caulen" or m.loai == "keora" then
				M._may = { loai = m.loai, a = chuThe, tran = 0.45 }
			end
			m = { loai = chon({ "can2", "thap", "canngucrong", "sat" }, chuThe, nil), a = chuThe, noi = true }
			treCat = 0
		end
	end
	m.matRo = dangNoi and not khongThayMat(m) and not HAI_NGUOI[m.loai] and m.loai ~= "quavai" and m.loai ~= "pov" and not QUA_VAI_B[m.loai]
	local keHoach: { number }? = if noi and duKien then mocCat(duKien, m, gy ~= nil) else nil
	-- D5: câu thoại (hoặc nhịp cắt) ngắn hơn cú máy chạy -> máy chạy nhanh hơn để tới đích trước khi cắt
	local hanChay = if keHoach and keHoach[1] and not khongThayMat(m) then keHoach[1] else duKien
	if hanChay and CHAY_LAU[m.loai] and m.loai ~= "xoayvong" and m.loai ~= "liavut" and CHAY_LAU[m.loai] > hanChay - 0.1 then
		m.nhanh = math.clamp(CHAY_LAU[m.loai] / math.max(hanChay - 0.15, 0.4), 1, 3)
	end
	-- cùng người, vừa cắt chưa tới 0,5 giây và góc vẫn hợp: giữ nguyên, khỏi cắt chớp nhoáng
	local daGiu = os.clock() - lanCat
	local vuaCat = hienTai and hienTai.a == chuThe and hienTai ~= m and not cauCuoi
		and ((daGiu < 0.9 and table.find(ds, hienTai.loai)) or (daGiu < M.nhip * 0.85 and not gy and (hienTai.canMat or not dangNoi)))
	vuaCat = (vuaCat and not (gocViec and hd)) or giuKhoi
	if not vuaCat and hienTai and hienTai.a and not moCanh and not hienTai.a._an and daGiu < 1.2 then
		-- cảnh trước mới lên hình: cho nó đủ 1,2 giây rồi mới cắt (tiếng đi trước hình), khỏi chớp nhoáng;
		-- câu ngắn thì chờ không quá 1/3 câu để người xem vẫn thấy mặt người nói
		treCat = math.max(treCat, math.min(1.2 - daGiu, if noi and duKien then math.max(duKien * 0.35, 0.3) else 1.2))
	end
	if not vuaCat then
		ghiLichSu(m.loai)
		-- C6 đánh / ngã: khung rộng thấy trọn động tác
		local khop = hd and not noi and not gy and (loaiHD == "danh" or loaiHD == "nga") and not M.chiDanCanh
			and m.loai ~= "trung" and m.loai ~= "doi" and not gocViec
		if khop then
			-- 2026-12-25: giữ trọn cú đánh / cú ngã trong MỘT khung rộng (trước đây 0,35 giây đã cắt -> chớp hình)
			cat({ loai = "canguoi", a = chuThe, b = b })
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
		hienTai.matRo = m.noi and hienTai.canMat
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
	-- góc viết trong kịch bản: hành động không lời thì giữ ít nhất 2,2 giây; có thoại thì vẫn cắt theo nhịp thoại
	-- (trước 2026-12-25 giữ cứng tới hết câu -> một góc 5-9 giây)
	local giuDau = if gy and gy.giu and not noi then 1.1 else 0
	task.spawn(function()
		local lan = 0
		if giuDau > 0 then
			task.wait(giuDau)
			if token ~= toi or not M.bat or C.camKhoa() then
				return
			end
		end
		local batDauNhom = os.clock()
		-- C3 CẮT NHỊP THEO LỜI THOẠI: biết độ dài giọng thì cắt đúng các mốc của mocCat; nói xong mà nhóm còn chạy
		-- (người khác đang làm nốt việc) thì cắt tiếp theo nhịp. Câu cuối phim: nói xong thì giữ yên.
		while true do
			local moc = if keHoach then keHoach[lan + 1] else nil
			if moc then
				task.wait(math.max(0.05, batDauNhom + moc - os.clock()))
			elseif keHoach and cauCuoi then
				return
			elseif keHoach and os.clock() < batDauNhom + (duKien :: number) + 0.3 then
				task.wait(batDauNhom + (duKien :: number) + 0.3 - os.clock())
			else
				task.wait(M.nhip * (0.75 + math.random() * 0.5))
			end
			if token ~= toi or not M.bat or C.camKhoa() then
				return
			end
			-- D5: cú máy còn đang chạy dở thì chờ chạy xong mới cắt (không cắt ngang lúc máy đang trượt)
			local con = if noi and hienTai and khongThayMat(hienTai) then 0 else conLaiChay(hienTai)
			if keHoach and con <= 0 then
				con = 1.2 - (os.clock() - lanCat) -- hai cú cắt không sát nhau quá
			end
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
			if not noi and lan <= 1 and PHAN_UNG_SAU[loaiHD or ""] then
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
			elseif noi and not cauCuoi and nghe and nghe.model.Parent and not nghe._an and not (hienTai and khongThayMat(hienTai))
				and (nghe.root.Position - a.root.Position).Magnitude < 45
				and (if keHoach and #keHoach >= 2 then lan % 3 == 1 and lan < #keHoach else keHoach ~= nil and #keHoach == 1 and RNG:NextNumber() < 0.15) then
				-- cảnh phản ứng của người nghe, rồi luôn quay lại mặt người nói
				local l2 = chon({ "can2", "sat", "trung34", "phanung" }, nghe, a)
				moi = { loai = l2, a = nghe, b = a }
			elseif noi then
				local nguon = GOC_THEO[gocCx(noi.cx) or ""] or GOC_THEO.thoai
				moi = { loai = gocKe(nguon, a, nghe), a = a, b = nghe, noi = true }
				moi.matRo = moi.loai ~= "quavai" and moi.loai ~= "pov" and not QUA_VAI_B[moi.loai]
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
	if m.a and m.a.model.Parent and not M.chiDanCanh and not hieu.chiaDoi and m.ne ~= nil then
		pcall(locNguoi, cf, m, m.a, M.fov(m))
	end
	if t >= (m._anLuc or 0) and (m.a or m.loai == "toanbay") then
		m._anLuc = t + 0.05
		local dg, bg = canThay(m, cf.Position)
		pcall(anCheMay, cf, dg, bg, if m.vatTruoc then m.vatTruoc else m.vat, m)
	end
	if t >= (m._soiLuc or (m.t0 or t) + 0.3) and m.a and m.a.model.Parent and not M.chiDanCanh then
		m._soiLuc = t + 0.4
		pcall(function()
			local a = m.a
			local cf = camera.CFrame -- máy THẬT đang quay (sau mọi bước chỉnh), không phải khung vừa tính
			local toi = phang(cf.Position - a.head.Position)
			local goc = if toi.Magnitude > 0.1 then math.deg(math.acos(math.clamp(toi.Unit:Dot(huongDau(a)), -1, 1))) else 0
			local c = cf:PointToObjectSpace(a.head.Position)
			local tanY = math.tan(math.rad(M.fov(m) / 2))
			local dg, bg = canThay(m, cf.Position)
			tiaChe.FilterDescendantsInstances = bg
			local che, vat = 0, ""
			for _, p in dg do
				local kq = workspace:Raycast(p, cf.Position - p, tiaChe)
				if chanThat(kq) then
					che += 1
					vat = (kq :: RaycastResult).Instance:GetFullName()
				end
			end
			local khungV = chanKhung(cf, -c.Z, bg)
			if khungV > 0 and vat == "" then
				for _, o in CHUM do
					local kq = workspace:Raycast(cf.Position, (cf.LookVector + cf.RightVector * o[1] + cf.UpVector * o[2]).Unit * math.clamp(-c.Z - 1.4, 0.8, 6), tiaChe)
					if chanThat(kq) and (kq :: RaycastResult).Normal.Y < 0.7 then
						vat = string.format("%s (%.1f,%.1f) xa %.1f", (kq :: RaycastResult).Instance:GetFullName(), o[1], o[2], (kq :: RaycastResult).Distance)
						break
					end
				end
			end
			print(string.format("[SOI] %s | %s | goc %d | x %.2f y %.2f | dau %.2f | che %d | vuong %d | noi %s | %s", m.loai, tostring(a.ten), goc,
				c.X / (-c.Z * tanY * 16 / 9), c.Y / (-c.Z * tanY), a.head.Size.Y / (2 * -c.Z * tanY), che, khungV, tostring(m.noi == true), if vaiHong(cf, m) then "VAI HONG" elseif m.giuB == nil and quangTien(cf, m) > 0 then "NGUOI CHAN" else vat))
		end)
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
	M.hienNguoiHet()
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
	if m and TAY_LAU[m.loai] and m.a and m.a.model.Parent and not tayXong(m) then
		return m.a
	end
	return nil
end
M.banTay = banTay

function M.khoiTao(ctx)
	C = ctx
end

return M
